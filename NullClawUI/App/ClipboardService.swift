import SwiftUI
#if canImport(UIKit)
    import UIKit
#elseif canImport(AppKit)
    import AppKit
#endif

/// Cross-platform clipboard access. The only place pasteboard APIs may be
/// called — unguarded UIKit pasteboard use elsewhere silently no-ops on macOS.
enum ClipboardService {
    /// Writes `text` to the system pasteboard as plain text.
    static func copy(_ text: String) {
        #if canImport(UIKit)
            UIPasteboard.general.string = text
        #elseif canImport(AppKit)
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        #endif
    }

    /// Reads the current plain-text pasteboard content, if any.
    static func currentText() -> String? {
        #if canImport(UIKit)
            UIPasteboard.general.string
        #elseif canImport(AppKit)
            NSPasteboard.general.string(forType: .string)
        #endif
    }

    /// Clears the pasteboard.
    static func clear() {
        #if canImport(UIKit)
            UIPasteboard.general.string = nil
        #elseif canImport(AppKit)
            NSPasteboard.general.clearContents()
        #endif
    }
}
