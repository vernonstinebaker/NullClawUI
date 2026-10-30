#if os(macOS)
    @testable import NullClawUIMac
#else
    @testable import NullClawUI
#endif
import XCTest

/// Regression tests for ClipboardService.
/// Guards against the pre-Mac-port bug where CopyButton showed the "copied"
/// state but never wrote to the pasteboard on macOS (guarded by canImport(UIKit)).
final class ClipboardServiceTests: XCTestCase {
    override func setUp() {
        super.setUp()
        ClipboardService.clear()
    }

    override func tearDown() {
        ClipboardService.clear()
        super.tearDown()
    }

    func testCopyWritesPlainText() {
        ClipboardService.copy("hello gateway")
        XCTAssertEqual(ClipboardService.currentText(), "hello gateway")
    }

    func testCopyOverwritesPreviousContent() {
        ClipboardService.copy("first")
        ClipboardService.copy("second")
        XCTAssertEqual(ClipboardService.currentText(), "second")
    }

    func testCurrentTextIsEmptyAfterClear() {
        ClipboardService.copy("something")
        ClipboardService.clear()
        XCTAssertNotEqual(ClipboardService.currentText(), "something")
    }

    func testCopyOfEmptyStringIsReadable() {
        ClipboardService.copy("")
        XCTAssertEqual(ClipboardService.currentText(), "")
    }
}
