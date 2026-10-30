import OSLog
import SwiftData
import SwiftUI

private let bootstrapLog = Logger(subsystem: "com.nullclaw.NullClawUI", category: "AppInit")

/// Shared bootstrap and root application state for both the iOS and macOS apps.
/// The platform `@main` structs are thin; all bootstrap logic lives here so both
/// platforms start identically and the sequence stays unit-testable.
@Observable
@MainActor
final class AppRootModel {
    // MARK: - Root state

    /// Held for the ModelContainer lifetime — the store's context references it.
    /// Nil during UI testing, where the test store owns its own in-memory container.
    let container: ModelContainer?

    let store: GatewayStore
    let conversationStore: ConversationStore
    let appModel: AppModel
    let gatewayVM: GatewayViewModel
    let chatVM: ChatViewModel
    let statusVM: GatewayStatusViewModel

    /// Periodic health monitor — nil during UI testing (no real gateway).
    var healthMonitor: GatewayHealthMonitor?

    /// In-flight setToken task spawned by the isPaired observer; cancelled before
    /// a new one starts to avoid racing token writes.
    private var setTokenTask: Task<Void, Never>?

    // MARK: - Init

    init(args: [String] = CommandLine.arguments) {
        if Self.isUITesting(args) {
            let isPaired = args.contains("--uitesting-paired") || args.contains("--uitesting-paired-multi")
            // --gateway-base <url> overrides the test profile URL so UI repros
            // can stream against a local mock gateway instead of 19999.
            let testURL = args.firstIndex(of: "--gateway-base")
                .flatMap { args[args.index(after: $0)...].first } ?? "http://127.0.0.1:19999"
            let fakeProfile = GatewayProfile(
                id: UUID(),
                name: isPaired ? "TestAgent" : "Local",
                url: testURL,
                isPaired: isPaired,
                requiresPairing: false // Test profiles don't require real pairing
            )
            let s = GatewayStore(testProfile: fakeProfile)

            // --uitesting-paired-multi: add a second gateway so the picker chevron appears.
            if args.contains("--uitesting-paired-multi") {
                _ = s.addProfile(name: "SecondAgent", url: "http://127.0.0.1:19998", requiresPairing: false)
            }

            let cs = ConversationStore(inMemory: true)
            let m = AppModel(store: s)

            if isPaired {
                m.isPaired = true
                m.isCheckingGateway = false
                m.connectionStatus = .online
                m.agentCard = AgentCard(
                    name: "TestAgent",
                    version: "0.0.1",
                    description: "Stub agent for UI tests",
                    capabilities: AgentCard.AgentCapabilities(
                        streaming: true,
                        multiModal: nil,
                        history: true
                    ),
                    accentColor: nil
                )
            }

            let gvm = GatewayViewModel(appModel: m)
            let cvm = ChatViewModel(appModel: m, client: gvm.client, conversationStore: cs)
            let svm = GatewayStatusViewModel(store: s)
            // For unpaired UI tests, skip the probe — show SettingsView immediately.
            if !isPaired {
                m.isCheckingGateway = false
            }

            container = nil
            store = s
            conversationStore = cs
            appModel = m
            gatewayVM = gvm
            chatVM = cvm
            statusVM = svm
            // healthMonitor stays nil for UI tests — no real gateway to poll.
            return
        }

        let container = Self.makeContainer()
        let s = GatewayStore(context: container.mainContext)
        Self.migrateAndSeed(s)

        let cs = ConversationStore(context: container.mainContext)
        cs.migrateFromUserDefaultsIfNeeded()

        let m = AppModel(store: s)
        let gvm = GatewayViewModel(appModel: m)
        let cvm = ChatViewModel(appModel: m, client: gvm.client, conversationStore: cs)
        let svm = GatewayStatusViewModel(store: s)

        self.container = container
        store = s
        conversationStore = cs
        appModel = m
        gatewayVM = gvm
        chatVM = cvm
        statusVM = svm
        // healthMonitor is created in setupGateway() so it can close over the fully
        // initialised root state by the time the first .task fires.
    }

    // MARK: - Bootstrap steps

    static func isUITesting(_ args: [String]) -> Bool {
        args.contains("--uitesting")
            || args.contains("--uitesting-paired")
            || args.contains("--uitesting-paired-multi")
    }

    /// Migration chain + default seeding. Safe to run on every launch: each step
    /// no-ops when there is nothing to migrate, and seeding only fires when the
    /// store is empty after migrations.
    static func migrateAndSeed(_ store: GatewayStore) {
        store.migrateFromUserDefaultsIfNeeded()
        store.migrateFromLegacyIfNeeded()
        store.migrateOpenGatewayFlagsIfNeeded()
        if store.profiles.isEmpty {
            _ = store.addProfile(name: "Local", url: "http://localhost:5111")
        }
    }

    /// Creates the SwiftData container: CloudKit-backed when available, else a
    /// local SQLite store in Application Support, else in-memory (logged — data
    /// will not persist).
    private static func makeContainer() -> ModelContainer {
        let schema = Schema([GatewayProfile.self, ConversationRecord.self])
        let cloudKitConfig = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: false,
            cloudKitDatabase: .automatic
        )
        do {
            let c = try ModelContainer(for: schema, configurations: cloudKitConfig)
            bootstrapLog.info("ModelContainer: CloudKit-backed store initialised.")
            return c
        } catch {
            // Fallback to local-only if CloudKit is unavailable (e.g., simulator without
            // a signed-in iCloud account).
            bootstrapLog
                .warning(
                    "ModelContainer: CloudKit init failed (\(error.localizedDescription, privacy: .public)); falling back to local SQLite."
                )
            do {
                // Explicit URL keeps the store in Application Support — never in-memory.
                // Using the url: overload of ModelConfiguration pins the SQLite file path.
                let storeURL = URL.applicationSupportDirectory
                    .appending(path: "NullClawUI", directoryHint: .isDirectory)
                    .appending(path: "default.store")
                try FileManager.default.createDirectory(
                    at: storeURL.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                let localConfig = ModelConfiguration(
                    "NullClawUI",
                    schema: schema,
                    url: storeURL,
                    allowsSave: true,
                    cloudKitDatabase: .none
                )
                let c = try ModelContainer(for: schema, configurations: localConfig)
                bootstrapLog.info("ModelContainer: local SQLite store at \(storeURL.path, privacy: .public).")
                return c
            } catch {
                // This should never happen on a real device; only on unit-test hosts where
                // Application Support is sandboxed away. Log prominently so we know.
                bootstrapLog
                    .error(
                        "ModelContainer: local SQLite init also failed (\(error.localizedDescription, privacy: .public)); using in-memory store — DATA WILL NOT PERSIST."
                    )
                let memConfig = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
                return try! ModelContainer(for: schema, configurations: memConfig)
            }
        }
    }

    // MARK: - Lifecycle (driven by RootView)

    func handleScenePhase(_ phase: ScenePhase) {
        switch phase {
        case .active:
            // Immediate check so the status badge updates without waiting for the
            // next 30 s tick. The monitor's loop itself also resumes from here.
            healthMonitor?.checkNow()
            healthMonitor?.start()
        case .background, .inactive:
            // Pause polling while backgrounded to conserve battery / network.
            healthMonitor?.stop()
        default:
            break
        }
    }

    func handleIsPairedChange(_ isPaired: Bool) {
        let args = CommandLine.arguments
        guard !args.contains("--uitesting"), !args.contains("--uitesting-paired") else { return }
        setTokenTask?.cancel()
        if isPaired {
            setTokenTask = Task {
                if
                    let tok = try? KeychainService.retrieveToken(for: appModel.gatewayURL),
                    !tok.isEmpty
                {
                    await gatewayVM.client.setToken(tok)
                }
            }
        } else {
            setTokenTask = Task { await gatewayVM.client.setToken(nil) }
        }
    }

    func handleMemoryPressure() {
        chatVM.handleMemoryPressure()
    }

    // MARK: - Gateway setup

    func setupGateway() async {
        let args = CommandLine.arguments
        guard !args.contains("--uitesting"), !args.contains("--uitesting-paired") else { return }

        if let profile = appModel.store.activeProfile {
            chatVM.setActiveProfile(profile)
        }

        if
            let tok = try? KeychainService.retrieveToken(for: appModel.gatewayURL),
            !tok.isEmpty
        {
            await gatewayVM.client.setToken(tok)
            if let id = appModel.store.activeProfileID ?? appModel.store.profiles.first?.id {
                appModel.store.setProfilePaired(id, isPaired: true)
            }
        } else {
            let probeResult = try? await gatewayVM.client.pair(code: "")
            if
                probeResult?.isEmpty == true,
                // Gateway returned 403 — open gateway, no token needed.
                // Mark requiresPairing=false so updateProfile never re-derives isPaired
                // from the Keychain (which would clobber it since no token is stored).
                let id = appModel.store.activeProfileID ?? appModel.store.profiles.first?.id
            {
                appModel.store.setProfileRequiresPairing(id, requiresPairing: false)
                appModel.store.setProfilePaired(id, isPaired: true)
            }
        }

        // Probe complete — ContentView can now route to MainTabView or SettingsView.
        appModel.isCheckingGateway = false

        // Initial connect (health + agent card fetch).
        await gatewayVM.connect()

        // Start the health monitor after the initial connect so the first status is
        // always driven by the explicit connect() call above. The monitor fires
        // chatVM.beginStream() on reconnect only if a stream was in-progress when
        // the gateway went offline.
        healthMonitor = GatewayHealthMonitor(
            appModel: appModel,
            clientProvider: { [gatewayVM] in gatewayVM.client },
            onReconnect: { [weak chatVM] in
                guard let chatVM else { return }
                if chatVM.isStreaming {
                    chatVM.beginStream()
                }
            }
        )
        healthMonitor?.start()
    }
}
