import SwiftUI

#if os(macOS)
    @main
    struct NullClawUIMacApp: App {
        var body: some Scene {
            WindowGroup {
                RootView()
            }
        }
    }
#endif
