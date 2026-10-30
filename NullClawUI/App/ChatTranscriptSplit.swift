import Foundation

/// Frozen/live transcript split (PiChat's chat structure): while a message
/// streams it is excluded from the frozen transcript — whose inputs then stay
/// constant across chunks — and rendered by the isolated live bubble, so
/// per-chunk updates never invalidate the completed history.
enum ChatTranscriptSplit {
    static func frozenMessages(_ messages: [ChatMessage], streamingID: UUID?) -> [ChatMessage] {
        guard let streamingID else { return messages }
        // Only the actively streaming message is excluded — a completed
        // message is never dropped from the frozen transcript.
        return messages.filter { !($0.id == streamingID && $0.isStreaming) }
    }

    /// Whether the frozen transcript needs rebuilding: message count changed
    /// or the streaming flag toggled. Per-chunk text growth changes neither,
    /// which is what keeps the frozen rows stable while tokens arrive.
    static func shouldRefreshFrozenRuns(
        previousCount: Int,
        count: Int,
        wasStreaming: Bool,
        isStreaming: Bool
    ) -> Bool {
        previousCount != count || wasStreaming != isStreaming
    }
}
