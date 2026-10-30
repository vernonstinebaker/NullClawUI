import Foundation

/// Extracts a thinking/reasoning section from accumulated assistant text,
/// mirroring the LLMChat sibling's semantics:
///
/// 1. Standard `<think>…</think>content` — both tags present.
/// 2. Fallback `…</think>content` — the opening tag was split across SSE
///    chunks and the accumulator missed it.
/// 3. No closing tag yet — everything is treated as main content, so a
///    partially-streamed `<think>` never flashes between states.
enum ThinkingContentExtractor {
    struct Result: Equatable {
        let thinking: String
        let mainContent: String
        let hasThinking: Bool
    }

    static func extract(from content: String) -> Result {
        if
            let start = content.range(of: "<think>"),
            let end = content.range(of: "</think>")
        {
            let thinking = String(content[start.upperBound ..< end.lowerBound])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let main = String(content[end.upperBound...])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return Result(thinking: thinking, mainContent: main, hasThinking: true)
        }

        if let end = content.range(of: "</think>") {
            let thinking = String(content[content.startIndex ..< end.lowerBound])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let main = String(content[end.upperBound...])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return Result(thinking: thinking, mainContent: main, hasThinking: true)
        }

        return Result(thinking: "", mainContent: content, hasThinking: false)
    }
}
