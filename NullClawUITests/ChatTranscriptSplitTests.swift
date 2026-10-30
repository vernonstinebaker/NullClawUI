#if os(macOS)
    @testable import NullClawUIMac
#else
    @testable import NullClawUI
#endif
import XCTest

/// Tests for the frozen/live transcript split (PiChat's chat structure):
/// while a message streams it is excluded from the frozen transcript — which
/// is then stable across chunks — and rendered by the isolated live bubble.
final class ChatTranscriptSplitTests: XCTestCase {
    private func message(_ text: String, streaming: Bool = false) -> ChatMessage {
        ChatMessage(role: "assistant", text: text, isStreaming: streaming)
    }

    func testNotStreamingKeepsAllMessagesFrozen() {
        let messages = [message("a"), message("b", streaming: false)]
        let frozen = ChatTranscriptSplit.frozenMessages(messages, streamingID: nil)
        XCTAssertEqual(frozen.count, 2)
    }

    func testStreamingMessageExcludedFromFrozen() {
        let streamingID = UUID()
        var streaming = message("partial answer", streaming: true)
        streaming = ChatMessage(id: streamingID, role: "assistant", text: "partial answer", isStreaming: true)
        let done = message("earlier answer")
        let messages = [done, streaming]

        let frozen = ChatTranscriptSplit.frozenMessages(messages, streamingID: streamingID)
        XCTAssertEqual(frozen.map(\.id), [done.id], "the streaming message must not be in the frozen transcript")
    }

    func testNonStreamingMessagesNeverExcluded() {
        let id = UUID()
        let idle = ChatMessage(id: id, role: "assistant", text: "done", isStreaming: false)
        let frozen = ChatTranscriptSplit.frozenMessages([idle], streamingID: id)
        XCTAssertEqual(frozen.map(\.id), [id], "only the actively streaming message is excluded")
    }

    // MARK: - Refresh gate

    func testRefreshGateTriggersOnCountChange() {
        XCTAssertTrue(ChatTranscriptSplit.shouldRefreshFrozenRuns(
            previousCount: 2,
            count: 3,
            wasStreaming: true,
            isStreaming: true
        ))
    }

    func testRefreshGateTriggersOnStreamingToggle() {
        XCTAssertTrue(ChatTranscriptSplit.shouldRefreshFrozenRuns(
            previousCount: 3,
            count: 3,
            wasStreaming: true,
            isStreaming: false
        ))
        XCTAssertTrue(ChatTranscriptSplit.shouldRefreshFrozenRuns(
            previousCount: 3,
            count: 3,
            wasStreaming: false,
            isStreaming: true
        ))
    }

    func testRefreshGateHoldsDuringStreamingChunks() {
        // Per-chunk text growth changes neither count nor streaming flag.
        XCTAssertFalse(ChatTranscriptSplit.shouldRefreshFrozenRuns(
            previousCount: 3,
            count: 3,
            wasStreaming: true,
            isStreaming: true
        ))
    }
}
