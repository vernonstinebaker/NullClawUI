import SwiftUI
#if canImport(UIKit)
    import UIKit
#endif

/// Root scene content shared by both apps: injects the root stores and view
/// models, tints from the agent card, and drives the gateway setup task and
/// lifecycle observers.
struct RootView: View {
    @State private var root = AppRootModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ContentView()
            .environment(root.store)
            .environment(root.conversationStore)
            .environment(root.appModel)
            .environment(root.gatewayVM)
            .environment(root.chatVM)
            .environment(root.statusVM)
            .tint(root.appModel.agentCard?.accentColor.flatMap(Color.init(hex:)) ?? .accentColor)
            .task {
                await root.setupGateway()
            }
            .onReceive(memoryWarningPublisher) { _ in
                root.handleMemoryPressure()
            }
            .onChange(of: scenePhase) { _, phase in
                root.handleScenePhase(phase)
            }
            .onChange(of: root.appModel.isPaired) { _, isPaired in
                root.handleIsPairedChange(isPaired)
            }
    }

    private var memoryWarningPublisher: NotificationCenter.Publisher {
        #if canImport(UIKit)
            NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)
        #else
            NotificationCenter.default.publisher(for: Notification.Name("_NullClaw_NoOp_MemoryWarning"))
        #endif
    }
}
