import SwiftUI
#if canImport(UIKit)
    import UIKit
#elseif canImport(AppKit)
    import AppKit
#endif

// MARK: - Attachment image decoding

/// Decodes attachment bytes into a SwiftUI `Image` using the platform image
/// type (UIImage on iOS/iPadOS, NSImage on macOS).
enum PlatformImage {
    static func decode(from data: Data) -> Image? {
        #if canImport(UIKit)
            guard let uiImage = UIImage(data: data) else { return nil }
            return Image(uiImage: uiImage)
        #elseif canImport(AppKit)
            guard let nsImage = NSImage(data: data) else { return nil }
            return Image(nsImage: nsImage)
        #endif
    }
}

// MARK: - Cross-platform semantic colors

/// Shared views reference the UIKit semantic grays/background directly; these
/// statics give both platforms the same names.
extension Color {
    static let systemBackground: Color = {
        #if canImport(UIKit)
            Color(uiColor: .systemBackground)
        #elseif canImport(AppKit)
            Color(nsColor: .windowBackgroundColor)
        #endif
    }()

    static let systemGray: Color = {
        #if canImport(UIKit)
            Color(uiColor: .systemGray)
        #elseif canImport(AppKit)
            Color(nsColor: .systemGray)
        #endif
    }()

    static let systemGray2: Color = {
        #if canImport(UIKit)
            Color(uiColor: .systemGray2)
        #elseif canImport(AppKit)
            // NSColor has no systemGray2; approximate with the base system gray.
            Color(nsColor: .systemGray).opacity(0.7)
        #endif
    }()

    static let systemGray3: Color = {
        #if canImport(UIKit)
            Color(uiColor: .systemGray3)
        #elseif canImport(AppKit)
            Color(nsColor: .systemGray).opacity(0.5)
        #endif
    }()
}

// MARK: - macOS shims for iOS-only SwiftUI modifiers

// NOTE: No unit test — pure API-compat shims; both targets compiling is the check.
#if os(macOS)
    /// Mirrors the UIKit keyboard-type members this app uses so `.keyboardType`
    /// call sites compile on macOS, where the modifier does not exist.
    enum UIKeyboardType {
        case URL
        case numberPad
        case decimalPad
        case emailAddress
    }

    /// Mirrors the autocapitalization members this app uses.
    enum TextInputAutocapitalization {
        case never
        case words
        case sentences
        case characters
    }

    /// Mirrors the iOS-only `NavigationBarTitleDisplayMode` enum members the
    /// shared views pass; the type does not exist on macOS.
    enum NavigationBarTitleDisplayMode {
        case automatic
        case large
        case inline
    }

    extension View {
        func keyboardType(_ type: UIKeyboardType) -> some View {
            self
        }

        func textInputAutocapitalization(_ autocapitalization: TextInputAutocapitalization?) -> some View {
            self
        }

        /// The title-display-mode modifier is iOS-only; a no-op on macOS.
        func navigationBarTitleDisplayMode(_ mode: NavigationBarTitleDisplayMode) -> some View {
            self
        }
    }
#endif

// MARK: - Toolbar placements

/// The iOS `.topBarLeading` / `.topBarTrailing` placements are unavailable on
/// macOS and cannot be shadowed by extension members, so shared views use
/// `ToolbarCompat.leading` / `.trailing` instead.
enum ToolbarCompat {
    static var leading: ToolbarItemPlacement {
        #if os(iOS)
            .topBarLeading
        #elseif os(macOS)
            .automatic
        #endif
    }

    static var trailing: ToolbarItemPlacement {
        #if os(iOS)
            .topBarTrailing
        #elseif os(macOS)
            .automatic
        #endif
    }
}
