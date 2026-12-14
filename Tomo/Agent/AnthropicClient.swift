import Foundation

/// Claude, over the Anthropic Messages API (raw HTTP: Swift has no official SDK).
@MainActor
struct AnthropicClient: ModelClient {
    let apiKey: String
    let model: String
    let provider = Provider.anthropic

    /// Models that take the server-side refusal fallback (`fallbacks: "default"`).
    private static let fallbackModels: Set<String> = [
        "claude-fable-5-2", "claude-fable-5-1", "claude-opus-5-5", "claude-opus-5", "claude-sonnet-5-5",
    ]

    func turn(system: String, history: [StoredMessage],
              onText: (String) -> Void, onOutage: () -> Void) async throws -> TurnResult {
        let request = try makeRequest(system: system, messages: History.anthropic(history))
        let message: MessageAccumulator = try await StreamTransport.stream(request, onText: onText, onOutage: onOutage)
        return message.turn
    }

    func toolResults(_ outputs: [ToolOutput]) -> [[String: Any]] {
        outputs.map { ["type": "tool_result", "tool_use_id": $0.call.id, "content": $0.text, "is_error": $0.isError] }
    }

    func textOnly(_ text: String) -> [[String: Any]] {
        [["type": "text", "text": text]]
    }

    /// Adaptive thinking and `effort` exist from the 4.6 generation on (and on every Fable/Mythos model).
    /// Older models in the fetched list get a plain request.
    private var isAdaptive: Bool {
        if model.contains("fable") || model.contains("mythos") { return true }
        let numbers = model.split(separator: "-").compactMap { $0.count <= 2 ? Int($0) : nil }
        guard let major = numbers.first else { return false }
        return (major, numbers.count > 1 ? numbers[1] : 0) >= (4, 6)
    }

    private func makeRequest(system: String, messages: [[String: Any]]) throws -> URLRequest {
        var request = URLRequest(url: provider.baseURL.appending(path: "messages"))
        request.httpMethod = "POST"
        request.timeoutInterval = provider.idleTimeout
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        request.setValue("application/json", forHTTPHeaderField: "content-type")

        var body: [String: Any] = [
            "model": model,
            "max_tokens": isAdaptive ? 64000 : 32000,
            "stream": true,
            "system": system,
            "messages": messages,
            "tools": TutorTools.definitions,
            // Auto-cache the growing prefix: system prompt + history are resent every tool turn.
            "cache_control": ["type": "ephemeral"],
        ]
        if isAdaptive {
            body["thinking"] = ["type": "adaptive"]
            body["output_config"] = ["effort": "medium"]
        }
        if Self.fallbackModels.contains(model) {
            // If a safety classifier declines, the API retries on a fallback model in the same call.
            request.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
            body["fallbacks"] = "default"
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }
}

/// Folds Messages API stream events into the final content blocks.
struct MessageAccumulator: StreamFolder {
    private var blocks: [Int: [String: Any]] = [:]
    private var toolJSON: [Int: String] = [:]
    private var invalid: [String: String] = [:]
    private var stopReason: String?

    init() {}

    var completeWithoutTerminal: Bool { false }

    var turn: TurnResult {
        let content = Self.prepareForReplay(blocks.keys.sorted().compactMap { blocks[$0] })
        let text = content
            .filter { $0["type"] as? String == "text" }
            .compactMap { $0["text"] as? String }
            .joined(separator: "\n\n")
        let calls = content
            .filter { $0["type"] as? String == "tool_use" }
            .map { block -> ToolCall in
                let id = block["id"] as? String ?? ""
                return ToolCall(id: id, name: block["name"] as? String ?? "",
                                input: block["input"] as? [String: Any] ?? [:], invalidRaw: invalid[id])
            }
        let stop: StopReason = switch stopReason {
        case "tool_use": .toolUse
        case "max_tokens": .maxTokens
        case "refusal": .refusal
        default: .endTurn
        }
        return TurnResult(stored: content, text: text, toolCalls: calls, stopReason: stop)
    }

    mutating func apply(_ sse: SSEEvent, onText: (String) -> Void) throws -> Bool {
        guard let event = (try? JSONSerialization.jsonObject(with: Data(sse.data.utf8))) as? [String: Any],
              let type = event["type"] as? String else { return false }
        let index = event["index"] as? Int ?? 0

        switch type {
        case "content_block_start":
            guard let block = event["content_block"] as? [String: Any] else { break }
            if block["type"] as? String == "tool_use" { toolJSON[index] = "" }
            blocks[index] = block

        case "content_block_delta":
            guard let delta = event["delta"] as? [String: Any], var block = blocks[index] else { break }
            switch delta["type"] as? String {
            case "text_delta":
                let text = delta["text"] as? String ?? ""
                block["text"] = (block["text"] as? String ?? "") + text
                onText(text)
            case "input_json_delta":
                toolJSON[index, default: ""] += delta["partial_json"] as? String ?? ""
            case "thinking_delta":
                block["thinking"] = (block["thinking"] as? String ?? "") + (delta["thinking"] as? String ?? "")
            case "signature_delta":
                block["signature"] = delta["signature"] as? String ?? ""
            default:
                break
            }
            blocks[index] = block

        case "content_block_stop":
            // Tools use eager input streaming, so the API does not validate their JSON: parse strictly.
            guard let raw = toolJSON[index], var block = blocks[index] else { break }
            if let object = History.parseObject(raw) {
                block["input"] = object
            } else {
                block["input"] = [String: Any]()
                invalid[block["id"] as? String ?? ""] = raw
            }
            blocks[index] = block

        case "message_delta":
            if let reason = (event["delta"] as? [String: Any])?["stop_reason"] as? String {
                stopReason = reason
            }

        case "message_stop":
            return true

        case "error":
            let error = event["error"] as? [String: Any]
            throw ProviderError(code: error?["type"] as? String ?? "api_error",
                                message: error?["message"] as? String ?? "Stream error")

        default:
            break
        }
        return false
    }

    /// Blocks are replayed exactly as received, with two adjustments the API requires:
    /// empty text blocks are dropped, and after a mid-reply model fallback only text blocks
    /// may come before the final `fallback` block (which stays where it appeared).
    static func prepareForReplay(_ blocks: [[String: Any]]) -> [[String: Any]] {
        let boundary = blocks.lastIndex { $0["type"] as? String == "fallback" }
        return blocks.enumerated().compactMap { index, block in
            let type = block["type"] as? String
            if type == "text" && (block["text"] as? String ?? "").isBlank { return nil }
            if let boundary, index < boundary, type != "text", type != "fallback" { return nil }
            return block
        }
    }
}
