import Foundation
import Observation

enum Route: Hashable {
    case chat(Int64)
}

@MainActor
@Observable
final class AppModel {
    @ObservationIgnored let workspace: Workspace
    @ObservationIgnored let store: ChatStore
    @ObservationIgnored let cards: CardStore

    var lessons: [Lesson] = []
    var path: [Route] = []

    var onboarded = UserDefaults.standard.bool(forKey: "onboarded") {
        didSet { UserDefaults.standard.set(onboarded, forKey: "onboarded") }
    }

    /// The language the learner is learning, by name (see `Language.named`).
    var languageName = UserDefaults.standard.string(forKey: "language") {
        didSet { UserDefaults.standard.set(languageName, forKey: "language") }
    }

    var language: Language? { languageName.map(Language.named) }

    var dailyMinutes = UserDefaults.standard.object(forKey: "dailyMinutes") as? Int ?? 15 {
        didSet { UserDefaults.standard.set(dailyMinutes, forKey: "dailyMinutes") }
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
        cards = CardStore(db: database.queue)
        Seed.ifEmpty(workspace)
        reloadLessons()
        // Installs from before the language choice were set up for Japanese.
        if languageName == nil && onboarded && !lessons.isEmpty { languageName = "Japanese" }
    }

    /// The deck for the language being learned, newest first.
    var deck: [Flashcard] = []

    func reloadLessons() {
        lessons = workspace.lessons()
        deck = cards.all(language: languageName)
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

    /// Saves what setup learned into the notes the agent reads at the start of every chat.
    /// A new language parks the old course and resumes or starts its own; the same language keeps both.
    func startCourse(language: Language, assessment: SelfAssessment, minutes: Int) {
        let newLanguage = languageName != language.name || lessons.isEmpty
        var resumed = false
        if newLanguage {
            if let current = languageName, !lessons.isEmpty { park(current) }
            resumed = unpark(language.name)
        }
        languageName = language.name
        dailyMinutes = minutes

        let note: String? = switch assessment.level {
        case .brandNew, .beginner: nil
        default: "the starter path is probably too easy. Check quickly in the first chat, mark known lessons done, and rewrite the path to fit."
        }
        updateProfile([
            ("Learning", language.name),
            ("Level", "\(assessment.profileLine) (self-reported during setup, confirm in the first chat)"),
            ("Daily time", "about \(minutes) minutes"),
            ("Note for Tomo", note),
        ])

        if newLanguage && !resumed {
            try? workspace.deleteAll(prefix: "/lessons/")
            for (path, content) in StarterPath.files(for: language) {
                _ = try? workspace.write(path, content: content)
            }
            _ = try? workspace.write("/learner/weak-spots.md", content: Seed.weakSpots)
        }
        reloadLessons()
    }

    /// Switches the course to another language from the home screen. Each language keeps its own
    /// path and weak spots (parked under /courses/<language>/), so switching back resumes where it was;
    /// cards are already kept per language. Level is unknown until Tomo checks in the first chat.
    func switchLanguage(to language: Language) {
        guard language.name != languageName else { return }
        if let current = languageName { park(current) }
        let resumed = unpark(language.name)
        languageName = language.name
        updateProfile([
            ("Learning", language.name),
            ("Level", resumed ? "see the notes from earlier \(language.name) lessons" : "unknown for \(language.name), check in the first chat"),
            ("Note for Tomo", resumed ? nil : "the learner just switched to \(language.name). Find their level in the first chat and adjust the path."),
        ])
        if !resumed {
            for (path, content) in StarterPath.files(for: language) {
                _ = try? workspace.write(path, content: content)
            }
            _ = try? workspace.write("/learner/weak-spots.md", content: Seed.weakSpots)
        }
        reloadLessons()
    }

    private func courseFolder(_ language: String) -> String {
        "/courses/" + language.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }.joined(separator: "-")
    }

    /// Moves the active path and weak spots out of the way, under the language's course folder.
    private func park(_ language: String) {
        let folder = courseFolder(language)
        try? workspace.deleteAll(prefix: folder + "/")
        for file in (try? workspace.list(prefix: "/lessons/")) ?? [] {
            _ = try? workspace.write(folder + file.path, content: file.content)
        }
        if let spots = try? workspace.read("/learner/weak-spots.md") {
            _ = try? workspace.write(folder + "/weak-spots.md", content: spots)
        }
        try? workspace.deleteAll(prefix: "/lessons/")
    }

    /// Brings a parked course back. Returns false if there was none.
    private func unpark(_ language: String) -> Bool {
        let folder = courseFolder(language)
        let parked = (try? workspace.list(prefix: folder + "/")) ?? []
        guard parked.contains(where: { $0.path.hasPrefix(folder + "/lessons/") }) else { return false }
        for file in parked {
            let path = String(file.path.dropFirst(folder.count))
            _ = try? workspace.write(path == "/weak-spots.md" ? "/learner/weak-spots.md" : path, content: file.content)
        }
        try? workspace.deleteAll(prefix: folder + "/")
        return true
    }

    /// Sets `- Key: value` lines in the learner profile, keeping everything else the agent wrote.
    /// A nil value removes the line.
    private func updateProfile(_ fields: [(key: String, value: String?)]) {
        let path = "/learner/profile.md"
        var lines = ((try? workspace.read(path)) ?? Seed.profile).components(separatedBy: "\n")
        // Older profiles said "Language:"; rename it in place so "Learning" keeps its spot near the top.
        if let index = lines.firstIndex(where: { $0.hasPrefix("- Language:") }) {
            lines[index] = "- Learning:" + lines[index].dropFirst("- Language:".count)
        }
        for (key, value) in fields {
            let prefix = "- \(key):"
            if let index = lines.firstIndex(where: { $0.hasPrefix(prefix) }) {
                if let value { lines[index] = "\(prefix) \(value)" } else { lines.remove(at: index) }
            } else if let value {
                lines.append("\(prefix) \(value)")
            }
        }
        _ = try? workspace.write(path, content: lines.joined(separator: "\n"))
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
            system: Prompt.system(workspace: workspace, lesson: lesson, language: language?.name))
    }

    func startOver(from conversationId: Int64) {
        let lessonPath = store.conversation(conversationId)?.lessonPath
        let lesson = lessons.first { $0.path == lessonPath }
        let id = newConversation(lesson: lesson)
        if !path.isEmpty { path[path.count - 1] = .chat(id) }
    }
}
