import Foundation

/// Builds a provider's request messages from stored chat history.
///
/// Every message is stored in the format of the provider that produced it. A message goes back to
/// that same provider exactly as received (Claude's thinking blocks, Gemini's thought signatures);
/// for any other provider it is converted, keeping only what that format understands. So a chat can
/// switch providers midway.
enum History {
    // MARK: Anthropic Messages

    static func anthropic(_ rows: [StoredMessage]) -> [[String: Any]] {
        rows.compactMap { row in
            if row.isUserText {
                return ["role": "user", "content": [["type": "text", "text": row.text]]]
            }
            if row.provider == Provider.anthropic.rawValue {
                return ["role": row.role, "content": row.content]
            }
            // From an OpenAI-style provider.
            if row.kind == "tool" {
                let results: [[String: Any]] = row.content.map { message in
                    ["type": "tool_result",
                     "tool_use_id": safeID(message["tool_call_id"] as? String ?? ""),
                     "content": message["content"] as? String ?? ""]
                }
                return ["role": "user", "content": results]
            }
            guard let message = row.content.first else { return nil }
            var blocks: [[String: Any]] = []
            if let text = message["content"] as? String, !text.isBlank {
                blocks.append(["type": "text", "text": text])
            }
            for call in message["tool_calls"] as? [[String: Any]] ?? [] {
                let function = call["function"] as? [String: Any] ?? [:]
                blocks.append(["type": "tool_use",
                               "id": safeID(call["id"] as? String ?? ""),
                               "name": function["name"] as? String ?? "",
                               "input": parseObject(function["arguments"] as? String) ?? [:]])
            }
            return blocks.isEmpty ? nil : ["role": "assistant", "content": blocks]
        }
    }

    // MARK: OpenAI Chat Completions

    static func openAI(_ rows: [StoredMessage], provider: Provider, system: String) -> [[String: Any]] {
        var messages: [[String: Any]] = [["role": "system", "content": system]]
        for row in rows {
            if row.isUserText {
                messages.append(["role": "user", "content": row.text])
            } else if row.provider == provider.rawValue {
                messages += row.content
            } else if row.provider != Provider.anthropic.rawValue {
                messages += row.content.map(portable)
            } else if row.kind == "tool" {
                for block in row.content where block["type"] as? String == "tool_result" {
                    messages.append(["role": "tool",
                                     "tool_call_id": block["tool_use_id"] as? String ?? "",
                                     "content": block["content"] as? String ?? ""])
                }
            } else {
                // A Claude turn: keep its text and tool calls; thinking blocks only mean something to Claude.
                let text = row.content
                    .filter { $0["type"] as? String == "text" }
                    .compactMap { $0["text"] as? String }
                    .joined(separator: "\n\n")
                let calls: [[String: Any]] = row.content
                    .filter { $0["type"] as? String == "tool_use" }
                    .map { block in
                        ["id": block["id"] as? String ?? "",
                         "type": "function",
                         "function": ["name": block["name"] as? String ?? "",
                                      "arguments": JSON.string(block["input"] as? [String: Any] ?? [:])]]
                    }
                if text.isBlank && calls.isEmpty { continue }
                var message: [String: Any] = ["role": "assistant", "content": text.isBlank ? NSNull() : text]
                if !calls.isEmpty { message["tool_calls"] = calls }
                messages.append(message)
            }
        }
        return messages
    }

    /// A message from another OpenAI-style provider, minus that provider's own extras.
    private static func portable(_ message: [String: Any]) -> [String: Any] {
        var out: [String: Any] = [:]
        for key in ["role", "content", "tool_call_id"] { out[key] = message[key] }
        if let calls = message["tool_calls"] as? [[String: Any]] {
            out["tool_calls"] = calls.map { call -> [String: Any] in
                let function = call["function"] as? [String: Any] ?? [:]
                return ["id": call["id"] ?? "", "type": "function",
                        "function": ["name": function["name"] ?? "", "arguments": function["arguments"] ?? "{}"]]
            }
        }
        return out
    }

    /// Claude tool ids must match ^[a-zA-Z0-9_-]+$.
    static func safeID(_ id: String) -> String {
        let cleaned = String(id.map { $0.isLetter && $0.isASCII || $0.isNumber && $0.isASCII || $0 == "_" || $0 == "-" ? $0 : "_" })
        return cleaned.isEmpty ? "call_\(UUID().uuidString.prefix(8))" : cleaned
    }

    static func parseObject(_ json: String?) -> [String: Any]? {
        guard let json else { return nil }
        let trimmed = json.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return [:] }
        return (try? JSONSerialization.jsonObject(with: Data(trimmed.utf8))) as? [String: Any]
    }
}

extension String {
    var isBlank: Bool { trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}
