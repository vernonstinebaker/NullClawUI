#if os(macOS)
    @testable import NullClawUIMac
#else
    @testable import NullClawUI
#endif
import XCTest

/// Regression tests for DocumentAttachmentLoader.
/// The pre-extraction ChatView code did `guard url.startAccessingSecurityScopedResource()
/// else { continue }` — which silently dropped plain (non-scoped) file URLs that
/// document pickers hand out for copied files, so attachments never loaded.
final class DocumentAttachmentLoaderTests: XCTestCase {
    private var tempDirectory: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        tempDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("NullClawUIDocLoader-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDirectory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempDirectory {
            try? FileManager.default.removeItem(at: tempDirectory)
        }
        try super.tearDownWithError()
    }

    private func writeFixture(_ name: String, _ bytes: Data) throws -> URL {
        let url = tempDirectory.appendingPathComponent(name)
        try bytes.write(to: url)
        return url
    }

    /// Plain temp URL — not security-scoped. This is the case the old guard dropped.
    func testLoadsPlainFileURL() throws {
        let bytes = Data([0x25, 0x50, 0x44, 0x46, 0x2D])
        let url = try writeFixture("report.pdf", bytes)
        let loaded = DocumentAttachmentLoader.load(from: [url])
        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded.first?.mimeType, "application/pdf")
        XCTAssertEqual(loaded.first?.data, bytes)
    }

    func testMapsKnownAndUnknownExtensions() throws {
        let pdf = try writeFixture("a.pdf", Data([1]))
        let txt = try writeFixture("b.txt", Data([2]))
        let bin = try writeFixture("c.unknownext", Data([3]))
        let loaded = DocumentAttachmentLoader.load(from: [pdf, txt, bin])
        XCTAssertEqual(loaded.map(\.mimeType), ["application/pdf", "text/plain", "application/octet-stream"])
    }

    func testSkipsUnreadableFiles() {
        let missing = tempDirectory.appendingPathComponent("missing.pdf")
        let loaded = DocumentAttachmentLoader.load(from: [missing])
        XCTAssertTrue(loaded.isEmpty)
    }
}
