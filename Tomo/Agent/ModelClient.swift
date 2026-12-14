import Foundation

enum StopReason {
    case endTurn, toolUse, maxTokens, refusal
}

struct ToolCall {
    let id: String
    let name: String
    let input: [String: Any]
    /// Set when the streamed arguments were not valid JSON; the tool is not run.
    let invalidRaw: String?
}

struct ToolOutput {
    let call: ToolCall
    let text: String
    let isError: Bool
}

struct TurnResult {
    /// The assistant turn in the provider's own format, saved and replayed unchanged.
    var stored: [[String: Any]]
    var text: String
    var toolCalls: [ToolCall]
    var stopReason: StopReason
}

/// One provider's way of running a turn. The agent loop in `ChatSession` is the same for all of them.
@MainActor
protocol ModelClient {
    var provider: Provider { get }
    func turn(system: String, history: [StoredMessage],
              onText: (String) -> Void, onOutage: () -> Void) async throws -> TurnResult
    /// Tool results in the provider's own format.
    func toolResults(_ outputs: [ToolOutput]) -> [[String: Any]]
    /// A text-only assistant turn, for replies cut off at the token limit.
    func textOnly(_ text: String) -> [[String: Any]]
}
