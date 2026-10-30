import SwiftUI

#if os(iOS)

    // MARK: - NullClawUIApp

    /// iOS/iPadOS entry point. All bootstrap logic lives in the shared
    /// `AppRootModel`; see also `NullClawUIMacApp` for the macOS entry point.
    @main
    struct NullClawUIApp: App {
        var body: some Scene {
            WindowGroup {
                RootView()
            }
        }
    }
#endif
