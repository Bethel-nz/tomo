import Foundation
import Observation

enum Route: Hashable {
    case chat(Int64)
}

enum StartingLevel: String, CaseIterable, Identifiable {
    case brandNew, someKana, readsKana, beyondKana

    var id: String { rawValue }

    var title: String {
        switch self {
        case .brandNew: "Brand new"
        case .someKana: "A little kana"
        case .readsKana: "I read kana"
        case .beyondKana: "Beyond kana"
        }
    }

    var detail: String {
        switch self {
        case .brandNew: "I can't read any Japanese yet"
        case .someKana: "I know a few hiragana"
        case .readsKana: "Hiragana and katakana are fine"
        case .beyondKana: "I know some kanji and grammar"
        }
    }

    var profileLine: String {
        switch self {
        case .brandNew: "complete beginner"
        case .someKana: "knows a few hiragana"
        case .readsKana: "reads hiragana and katakana"
        case .beyondKana: "knows some kanji and grammar"
        }
    }
}

@MainActor
@Observable
final class AppModel {
    @ObservationIgnored let workspace: Workspace
    @ObservationIgnored let store: ChatStore

    var lessons: [Lesson] = []
    var path: [Route] = []

    var onboarded = UserDefaults.standard.bool(forKey: "onboarded") {
        didSet { UserDefaults.standard.set(onboarded, forKey: "onboarded") }
    }

    /// The provider new turns run on.
    var provider = Provider(rawValue: UserDefaults.standard.string(forKey: "provider") ?? "") ?? .anthropic {
        didSet { UserDefaults.standard.set(provider.rawValue, forKey: "provider") }
    }

    private(set) var connected: Set<Provider> = Set(Provider.allCases.filter { $0.storedKey != nil })
    private(set) var catalogs: [Provider: [ModelInfo]] = Dictionary(
        uniqueKeysWithValues: Provider.allCases.map { ($0, ModelCatalog.cached($0)) })
    private var selections = UserDefaults.standard.dictionary(forKey: "selectedModels") as? [String: String] ?? [:] {
        didSet { UserDefaults.standard.set(selections, forKey: "selectedModels") }
    }

    init() {
        let database: AppDatabase
        do {
            database = try AppDatabase()
        } catch {
            fatalError("Could not open the database: \(error)")
        }
        workspace = Workspace(db: database.queue)
        store = ChatStore(db: database.queue)
        Seed.ifEmpty(workspace)
        reloadLessons()
    }

    func reloadLessons() {
        lessons = workspace.lessons()
    }

    // MARK: Providers and models

    func hasKey(_ provider: Provider) -> Bool { connected.contains(provider) }

    func catalog(_ provider: Provider) -> [ModelInfo] { catalogs[provider] ?? [] }

    func selectedModel(_ provider: Provider) -> String? {
        selections[provider.rawValue] ?? ModelCatalog.recommended(provider, in: catalog(provider))
    }

    func modelName(_ provider: Provider) -> String? {
        guard let id = selectedModel(provider) else { return nil }
        return catalog(provider).first { $0.id == id }?.name ?? id
    }

    /// Picking a model also makes its provider the active one.
    func select(_ modelID: String, for provider: Provider) {
        selections[provider.rawValue] = modelID
        self.provider = provider
    }

    /// Checks the key by fetching the provider's model list; saves it only if that works.
    func connect(_ provider: Provider, key raw: String) async throws {
        let key = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let models = try await ModelCatalog.fetch(provider, key: key)
        Keychain.save(key, account: provider.keychainAccount)
        connected.insert(provider)
        setCatalog(models, for: provider)
        if selections[provider.rawValue] == nil, let recommended = ModelCatalog.recommended(provider, in: models) {
            selections[provider.rawValue] = recommended
        }
        self.provider = provider
    }

    func refreshModels(_ provider: Provider) async throws {
        guard let key = provider.storedKey else { return }
        setCatalog(try await ModelCatalog.fetch(provider, key: key), for: provider)
    }

    func removeKey(_ provider: Provider) {
        Keychain.delete(account: provider.keychainAccount)
        connected.remove(provider)
    }

    func makeClient() -> (any ModelClient)? {
        guard let key = provider.storedKey, let model = selectedModel(provider) else { return nil }
        switch provider.format {
        case .anthropic: return AnthropicClient(apiKey: key, model: model)
        case .openAI: return OpenAIClient(provider: provider, apiKey: key, model: model)
        }
    }

    private func setCatalog(_ models: [ModelInfo], for provider: Provider) {
        catalogs[provider] = models
        ModelCatalog.store(models, for: provider)
    }

    // MARK: Onboarding

    /// Seeds the learner profile the agent reads at the start of every chat.
    func saveStartingProfile(level: StartingLevel?, goals: [String]) {
        var lines = [
            "# Learner profile",
            "Tomo keeps this current. Facts about the learner, not lesson content.",
            "",
            "- Language: Japanese",
            "- Level: \(level?.profileLine ?? "unknown") (self-reported during setup, confirm in the first chat)",
            "- Native language: unknown",
            "- Goals: \(goals.isEmpty ? "unknown" : goals.joined(separator: ", "))",
            "- Interests: unknown",
            "- How they like to learn: unknown",
        ]
        if level == .readsKana || level == .beyondKana {
            lines.append("- Note for Tomo: the hiragana path is probably too easy. Check quickly in the first chat, mark known lessons done, and plan what comes next.")
        }
        _ = try? workspace.write("/learner/profile.md", content: lines.joined(separator: "\n"))
    }

    // MARK: Chats

    func open(_ lesson: Lesson) {
        let id = store.latestConversation(lessonPath: lesson.path) ?? newConversation(lesson: lesson)
        path.append(.chat(id))
    }

    func openFreeTalk() {
        let id = store.latestConversation(lessonPath: nil) ?? newConversation(lesson: nil)
        path.append(.chat(id))
    }

    func openConversation(_ id: Int64) {
        path.append(.chat(id))
    }

    /// Starts a chat: reads the agent's notes now and freezes them into this chat's system prompt.
    func newConversation(lesson: Lesson?) -> Int64 {
        store.createConversation(
            title: lesson?.title ?? "Free talk",
            lessonPath: lesson?.path,
            system: Prompt.system(workspace: workspace, lesson: lesson))
    }

    func startOver(from conversationId: Int64) {
        let lessonPath = store.conversation(conversationId)?.lessonPath
        let lesson = lessons.first { $0.path == lessonPath }
        let id = newConversation(lesson: lesson)
        if !path.isEmpty { path[path.count - 1] = .chat(id) }
    }
}
