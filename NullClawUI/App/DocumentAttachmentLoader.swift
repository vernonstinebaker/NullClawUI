import Foundation
import UniformTypeIdentifiers

/// Decodes picked document URLs into attachment payloads. Handles both
/// security-scoped URLs (macOS `fileImporter`, iOS pickers handing out
/// out-of-sandbox URLs) and plain file URLs (picker temp copies), which
/// `startAccessingSecurityScopedResource` rejects.
enum DocumentAttachmentLoader {
    struct LoadedAttachment {
        let mimeType: String
        let data: Data
    }

    static func load(from urls: [URL]) -> [LoadedAttachment] {
        urls.compactMap { url in
            guard let data = readData(at: url) else { return nil }
            let mimeType = UTType(filenameExtension: url.pathExtension)?
                .preferredMIMEType ?? "application/octet-stream"
            return LoadedAttachment(mimeType: mimeType, data: data)
        }
    }

    private static func readData(at url: URL) -> Data? {
        let scoped = url.startAccessingSecurityScopedResource()
        if scoped {
            defer { url.stopAccessingSecurityScopedResource() }
        }
        return try? Data(contentsOf: url)
    }
}
