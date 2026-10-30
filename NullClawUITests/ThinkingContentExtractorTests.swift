#if os(macOS)
    @testable import NullClawUIMac
#else
    @testable import NullClawUI
#endif
import XCTest

/// Tests for splitting `<think>…</think>` reasoning out of accumulated
/// assistant text, following the LLMChat sibling's extractor semantics —
/// including the split-across-SSE-chunks fallback where only the closing
/// tag survived.
final class ThinkingContentExtractorTests: XCTestCase {
    func testNoThinkingTagsReturnsContentUnchanged() {
        let result = ThinkingContentExtractor.extract(from: "Just a plain answer.")
        XCTAssertFalse(result.hasThinking)
        XCTAssertEqual(result.thinking, "")
        XCTAssertEqual(result.mainContent, "Just a plain answer.")
    }

    func testBothTagsPresent() {
        let result = ThinkingContentExtractor.extract(from: "<think>reason step 1\nstep 2</think>The answer is 4.")
        XCTAssertTrue(result.hasThinking)
        XCTAssertEqual(result.thinking, "reason step 1\nstep 2")
        XCTAssertEqual(result.mainContent, "The answer is 4.")
    }

    func testClosingTagOnlyFromSplitChunk() {
        // The opening <think> was swallowed by a chunk boundary mid-stream.
        let result = ThinkingContentExtractor.extract(from: "partial reasoning</think>The answer is 4.")
        XCTAssertTrue(result.hasThinking)
        XCTAssertEqual(result.thinking, "partial reasoning")
        XCTAssertEqual(result.mainContent, "The answer is 4.")
    }

    func testWhitespaceTrimmedAroundSections() {
        let result = ThinkingContentExtractor.extract(from: "<think>\n  musing  \n</think>\n\n  answer  \n")
        XCTAssertEqual(result.thinking, "musing")
        XCTAssertEqual(result.mainContent, "answer")
    }

    func testEmptyInputYieldsNoThinking() {
        let result = ThinkingContentExtractor.extract(from: "")
        XCTAssertFalse(result.hasThinking)
        XCTAssertEqual(result.mainContent, "")
    }

    func testMultilineMarkdownContentPreserved() {
        let content = "<think>plan</think>## Heading\n- a\n- b\n\n```swift\nlet x = 1\n```"
        let result = ThinkingContentExtractor.extract(from: content)
        XCTAssertEqual(result.thinking, "plan")
        XCTAssertEqual(result.mainContent, "## Heading\n- a\n- b\n\n```swift\nlet x = 1\n```")
    }

    /// Mid-stream state: only the opening tag exists so far — nothing is
    /// treated as thinking until the closing tag arrives.
    func testOpeningTagWithoutCloserStaysMainContent() {
        let result = ThinkingContentExtractor.extract(from: "<think>still reasoning…")
        XCTAssertFalse(result.hasThinking)
        XCTAssertEqual(result.mainContent, "<think>still reasoning…")
    }
}
