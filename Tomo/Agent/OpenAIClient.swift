import Foundation

/// OpenAI-style Chat Completions: OpenAI itself, Gemini's OpenAI-compatible endpoint, and OpenRouter.
@MainActor
struct OpenAIClient: ModelClient {
    let provider: Provider
    let apiKey: String
    let model: String

    func turn(system: String, history: [StoredMessage],
              onText: (String) -> Void, onOutage: () -> Void) async throws -> TurnResult {
        var request = URLRequest(url: provider.baseURL.appending(path: "chat/completions"))
        request.httpMethod = "POST"
        request.timeoutInterval = provider.idleTimeout
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "authorization")
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        let body: [String: Any] = [
            "model": model,
            "stream": true,
            "messages": History.openAI(history, provider: provider, system: system),
            "tools": TutorTools.openAIDefinitions,
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let completion: ChatCompletionAccumulator = try await StreamTransport.stream(
            request, onText: onText, onOutage: onOutage)
        return completion.turn
    }

    func toolResults(_ outputs: [ToolOutput]) -> [[String: Any]] {
        // Chat Completions has no error flag on tool results, so errors say so in the text.
        outputs.map { ["role": "tool", "tool_call_id": $0.call.id,
                       "content": $0.isError ? "Error: \($0.text)" : $0.text] }
    }

    func textOnly(_ text: String) -> [[String: Any]] {
        [["role": "assistant", "content": text]]
    }
}

/// Folds Chat Completions chunks into one assistant message.
struct ChatCompletionAccumulator: StreamFolder {
    private var text = ""
    private var calls: [Int: [String: Any]] = [:]
    private var finishReason: String?

    init() {}

    var completeWithoutTerminal: Bool { finishReason != nil }

    var turn: TurnResult {
        let ordered = calls.keys.sorted().compactMap { calls[$0] }
        var message: [String: Any] = ["role": "assistant", "content": text.isEmpty ? NSNull() : text]
        if !ordered.isEmpty { message["tool_calls"] = ordered }

        let toolCalls = ordered.map { call -> ToolCall in
            let function = call["function"] as? [String: Any] ?? [:]
            let raw = function["arguments"] as? String ?? ""
            let input = History.parseObject(raw)
            return ToolCall(id: call["id"] as? String ?? "", name: function["name"] as? String ?? "",
                            input: input ?? [:], invalidRaw: input == nil ? raw : nil)
        }
        // Some compatible servers finish with "stop" even when they call tools.
        let stop: StopReason = switch finishReason {
        case "length": .maxTokens
        case "content_filter": .refusal
        default: toolCalls.isEmpty ? .endTurn : .toolUse
        }
        let stored = text.isBlank && ordered.isEmpty ? [] : [message]
        return TurnResult(stored: stored, text: text, toolCalls: toolCalls, stopReason: stop)
    }

    mutating func apply(_ sse: SSEEvent, onText: (String) -> Void) throws -> Bool {
        if sse.data.trimmingCharacters(in: .whitespaces) == "[DONE]" { return true }
        guard let chunk = (try? JSONSerialization.jsonObject(with: Data(sse.data.utf8))) as? [String: Any] else {
            return false
        }
        if let error = chunk["error"] as? [String: Any] {
            // OpenRouter reports mid-stream failures as a chunk with an error object.
            let status = error["code"] as? Int
            throw ProviderError(code: status == nil ? (error["code"] as? String ?? "api_error") : "api_error",
                                message: error["message"] as? String ?? "Stream error", status: status)
        }
        guard let choice = (chunk["choices"] as? [[String: Any]])?.first else { return false }

        if let delta = choice["delta"] as? [String: Any] {
            if let content = delta["content"] as? String, !content.isEmpty {
                text += content
                onText(content)
            }
            for part in delta["tool_calls"] as? [[String: Any]] ?? [] {
                merge(part)
            }
        }
        if let reason = choice["finish_reason"] as? String {
            finishReason = reason
        }
        return false
    }

    /// Tool calls stream in pieces keyed by `index`. Extra fields a provider attaches (Gemini's
    /// thought signatures) are kept, so the call goes back to that provider exactly as it came.
    private mutating func merge(_ part: [String: Any]) {
        let index = part["index"] as? Int ?? (part["id"] != nil ? calls.count : max(calls.count - 1, 0))
        var call = calls[index] ?? ["type": "function", "function": ["name": "", "arguments": ""] as [String: Any]]
        for (key, value) in part where key != "index" && key != "function" {
            if key == "id" {
                if let id = value as? String, !id.isEmpty { call["id"] = id }
            } else {
                call[key] = value
            }
        }
        if let piece = part["function"] as? [String: Any] {
            var function = call["function"] as? [String: Any] ?? [:]
            if let name = piece["name"] as? String, (function["name"] as? String ?? "").isEmpty {
                function["name"] = name
            }
            if let arguments = piece["arguments"] as? String {
                function["arguments"] = (function["arguments"] as? String ?? "") + arguments
            }
            for (key, value) in piece where key != "name" && key != "arguments" { function[key] = value }
            call["function"] = function
        }
        if call["id"] == nil { call["id"] = "call_\(index)_\(UUID().uuidString.prefix(8))" }
        calls[index] = call
    }
}
