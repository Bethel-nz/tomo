import Foundation

enum WireFormat {
    /// Anthropic Messages API.
    case anthropic
    /// OpenAI-style Chat Completions (OpenAI, Gemini's compatible endpoint, OpenRouter).
    case openAI
}

enum Provider: String, CaseIterable, Identifiable {
    case anthropic, openai, gemini, openrouter

    var id: String { rawValue }

    var name: String {
        switch self {
        case .anthropic: "Claude"
        case .openai: "OpenAI"
        case .gemini: "Gemini"
        case .openrouter: "OpenRouter"
        }
    }

    var blurb: String {
        switch self {
        case .anthropic: "Opus, Sonnet and Haiku, by Anthropic"
        case .openai: "GPT models"
        case .gemini: "Gemini models, by Google"
        case .openrouter: "Hundreds of models, one key"
        }
    }

    var symbol: String {
        switch self {
        case .anthropic: "sparkle"
        case .openai: "circle.hexagongrid"
        case .gemini: "diamond"
        case .openrouter: "arrow.triangle.branch"
        }
    }

    var format: WireFormat { self == .anthropic ? .anthropic : .openAI }

    var baseURL: URL {
        switch self {
        case .anthropic: URL(string: "https://api.anthropic.com/v1")!
        case .openai: URL(string: "https://api.openai.com/v1")!
        case .gemini: URL(string: "https://generativelanguage.googleapis.com/v1beta/openai")!
        case .openrouter: URL(string: "https://openrouter.ai/api/v1")!
        }
    }

    var keyPlaceholder: String {
        switch self {
        case .anthropic: "sk-ant-…"
        case .openai: "sk-…"
        case .gemini: "AIza…"
        case .openrouter: "sk-or-…"
        }
    }

    var keyPage: URL {
        switch self {
        case .anthropic: URL(string: "https://platform.claude.com/settings/keys")!
        case .openai: URL(string: "https://platform.openai.com/api-keys")!
        case .gemini: URL(string: "https://aistudio.google.com/apikey")!
        case .openrouter: URL(string: "https://openrouter.ai/keys")!
        }
    }

    var keychainAccount: String { "\(rawValue)-api-key" }

    var storedKey: String? {
        guard let key = Keychain.load(account: keychainAccount), !key.isEmpty else { return nil }
        return key
    }

    /// How long silence means a dead connection. Claude pings while it thinks; OpenAI-style streams
    /// can stay silent while a reasoning model thinks, so they get longer.
    var idleTimeout: TimeInterval { self == .anthropic ? 90 : 240 }
}

struct ModelInfo: Codable, Hashable, Identifiable {
    let id: String
    let name: String
}

/// Model lists, fetched live from each provider. Fetching also proves the key works.
@MainActor
enum ModelCatalog {
    static func fetch(_ provider: Provider, key: String) async throws -> [ModelInfo] {
        switch provider {
        case .anthropic:
            var request = URLRequest(url: provider.baseURL.appending(path: "models")
                .appending(queryItems: [URLQueryItem(name: "limit", value: "100")]))
            request.setValue(key, forHTTPHeaderField: "x-api-key")
            request.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
            return try await list(request).compactMap { model in
                guard let id = model["id"] as? String else { return nil }
                return ModelInfo(id: id, name: model["display_name"] as? String ?? id)
            }

        case .openai:
            return try await list(bearer(provider, "models", key: key))
                .compactMap { model -> (ModelInfo, Double)? in
                    guard let id = model["id"] as? String, isOpenAIChat(id) else { return nil }
                    return (ModelInfo(id: id, name: id), model["created"] as? Double ?? 0)
                }
                .sorted { $0.1 > $1.1 }
                .map(\.0)

        case .gemini:
            return try await list(bearer(provider, "models", key: key))
                .compactMap { model -> ModelInfo? in
                    guard var id = model["id"] as? String else { return nil }
                    if id.hasPrefix("models/") { id = String(id.dropFirst(7)) }
                    return isGeminiChat(id) ? ModelInfo(id: id, name: id) : nil
                }
                .sorted { $0.id > $1.id }

        case .openrouter:
            // The model list is public, so check the key on its own first.
            _ = try await get(bearer(provider, "key", key: key))
            return try await list(bearer(provider, "models", key: key)).compactMap { model in
                guard let id = model["id"] as? String,
                      (model["supported_parameters"] as? [String])?.contains("tools") == true else { return nil }
                return ModelInfo(id: id, name: model["name"] as? String ?? id)
            }
        }
    }

    /// A sensible default from a fetched list: the strongest general model, not a mini.
    static func recommended(_ provider: Provider, in models: [ModelInfo]) -> String? {
        let ids = models.map(\.id)
        switch provider {
        case .anthropic:
            return ids.contains("claude-opus-5-5") ? "claude-opus-5-5" : (ids.first ?? "claude-opus-5-5")
        case .openai:
            return ids.first { $0.hasPrefix("gpt-") && !$0.contains("mini") && !$0.contains("nano") } ?? ids.first
        case .gemini:
            return ids.first { $0.contains("pro") && !$0.contains("preview") } ?? ids.first { $0.contains("pro") } ?? ids.first
        case .openrouter:
            return ids.first { $0.hasPrefix("anthropic/claude-opus") } ?? ids.first
        }
    }

    static func isOpenAIChat(_ id: String) -> Bool {
        let families = ["gpt-", "o1", "o3", "o4", "o5", "chatgpt-"]
        let notChat = ["audio", "realtime", "tts", "transcribe", "search", "image", "embedding", "instruct",
                       "codex", "deep-research", "computer-use", "moderation"]
        return families.contains { id.hasPrefix($0) } && !notChat.contains { id.contains($0) }
    }

    static func isGeminiChat(_ id: String) -> Bool {
        let notChat = ["embedding", "tts", "image", "live", "audio", "aqa", "robotics", "computer-use"]
        return id.hasPrefix("gemini") && !notChat.contains { id.contains($0) }
    }

    // MARK: Cache

    static func cached(_ provider: Provider) -> [ModelInfo] {
        guard let data = UserDefaults.standard.data(forKey: "models.\(provider.rawValue)") else { return [] }
        return (try? JSONDecoder().decode([ModelInfo].self, from: data)) ?? []
    }

    static func store(_ models: [ModelInfo], for provider: Provider) {
        UserDefaults.standard.set(try? JSONEncoder().encode(models), forKey: "models.\(provider.rawValue)")
    }

    // MARK: HTTP

    private static func bearer(_ provider: Provider, _ path: String, key: String) -> URLRequest {
        var request = URLRequest(url: provider.baseURL.appending(path: path))
        request.setValue("Bearer \(key)", forHTTPHeaderField: "authorization")
        return request
    }

    private static func list(_ request: URLRequest) async throws -> [[String: Any]] {
        try await get(request)["data"] as? [[String: Any]] ?? []
    }

    private static func get(_ request: URLRequest) async throws -> [String: Any] {
        var request = request
        request.timeoutInterval = 20
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw ProviderError.wrap(error)
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw ProviderError.from(status: status, body: data, retryAfterHeader: nil) }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
    }
}
