import SwiftUI

// MARK: - Tab selection

enum AppTab: Hashable {
    case servers
    case chat
}

// MARK: - iPad Sidebar Selection

/// Sidebar selection. Each server row carries its own `server(id)` value —
/// tagging every row with a shared `.servers` value made `List(selection:)`
/// highlight all server rows at once.
enum SidebarSelection: Hashable {
    case chat
    case servers
    case server(UUID)
}

// MARK: - MainTabView

struct MainTabView: View {
    #if os(iOS)
        @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif
    @Environment(GatewayStore.self) private var gatewayStore

    var gatewayViewModel: GatewayViewModel
    var chatViewModel: ChatViewModel

    @State private var sidebarSelection: SidebarSelection = .chat
    @State private var selectedTab: AppTab = .servers

    var body: some View {
        #if os(iOS)
            if horizontalSizeClass == .regular {
                ipadBody
            } else {
                iphoneBody
            }
        #else
            macBody
        #endif
    }

    // macOS: sidebar NavigationSplitView. Same semantics as the iPad shell —
    // picking a server row routes to the servers dashboard.
    // NOTE: No unit test — pure layout change; covered by visual inspection.
    #if os(macOS)
        private var macBody: some View {
            NavigationSplitView {
                List(selection: $sidebarSelection) {
                    Label("Chat", systemImage: "bubble.left.and.bubble.right.fill")
                        .tag(SidebarSelection.chat)

                    Section("Servers") {
                        ForEach(gatewayStore.profiles) { profile in
                            Label(profile.name, systemImage: "server.rack")
                                .tag(SidebarSelection.server(profile.id))
                        }
                    }
                }
                .listStyle(.sidebar)
                .navigationTitle("NullClaw")
            } detail: {
                switch sidebarSelection {
                case .chat:
                    ChatView(viewModel: chatViewModel, gatewayViewModel: gatewayViewModel)
                case .servers, .server:
                    NavigationStack {
                        ServersView()
                    }
                }
            }
            .onChange(of: chatViewModel.chatTabRequested) { _, _ in
                sidebarSelection = .chat
            }
        }
    #endif

    // iPad: two-column NavigationSplitView.
    private var ipadBody: some View {
        NavigationSplitView {
            List {
                Section {
                    Button {
                        sidebarSelection = .chat
                    } label: {
                        Label("Chat", systemImage: "bubble.left.and.bubble.right.fill")
                    }
                    .listRowBackground(sidebarSelection == .chat ? Color.accentColor.opacity(0.08) : nil)
                }

                Section("Servers") {
                    ForEach(gatewayStore.profiles) { profile in
                        Button {
                            sidebarSelection = .server(profile.id)
                        } label: {
                            Label(profile.name, systemImage: "server.rack")
                        }
                        .listRowBackground(sidebarSelection == .server(profile.id) ? Color.accentColor
                            .opacity(0.08) : nil)
                    }
                }
            }
            .listStyle(.sidebar)
            .navigationTitle("NullClaw")
        } detail: {
            switch sidebarSelection {
            case .chat:
                ChatView(viewModel: chatViewModel, gatewayViewModel: gatewayViewModel)
            case .servers, .server:
                NavigationStack {
                    ServersView()
                }
            }
        }
    }

    // iPhone: Servers (1st), Chat (2nd) — centered tab bar
    private var iphoneBody: some View {
        TabView(selection: $selectedTab) {
            Tab("Servers", systemImage: "server.rack", value: AppTab.servers) {
                NavigationStack {
                    ServersView()
                }
            }
            Tab("Chat", systemImage: "bubble.left.and.bubble.right.fill", value: AppTab.chat) {
                ChatView(viewModel: chatViewModel, gatewayViewModel: gatewayViewModel)
            }
        }
        .onChange(of: chatViewModel.chatTabRequested) { _, _ in
            selectedTab = .chat
        }
    }
}
