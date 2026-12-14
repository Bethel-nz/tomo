import Foundation
import Observation

/// Runs one chat: sends the learner's message, streams the reply, and executes the agent's
/// file tools until it stops asking for them. Every turn is written to SQLite as it happens.
@MainActor
@Observable
final class ChatSession {
    let conversationId: Int64
    let title: String
    let lessonPath: String?

    private(set) var items: [ChatItem] = []
    private(set) var streamingText = ""
    private(set) var activity: String?
    private(set) var isWorking = false
    var error: String?

    @ObservationIgnored private let app: AppModel
    @ObservationIgnored private let system: String
    @ObservationIgnored private var task: Task<Void, Never>?

    private static let maxToolRounds = 16

    init(app: AppModel, conversationId: Int64) {
        self.app = app
        self.conversationId = conversationId
        let conversation = app.store.conversation(conversationId)
        title = conversation?.title ?? "Chat"
        lessonPath = conversation?.lessonPath
        system = conversation?.system ?? ""
        items = app.store.items(conversationId)
    }

    func send(_ raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isWorking else { return }
        guard let client = app.makeClient() else {
            error = app.hasKey(app.provider)
                ? "Choose a \(app.provider.name) model in Settings to start."
                : "Connect a model in Settings to start."
            return
        }
        error = nil
        app.store.append(conversationId, role: "user", kind: "chat", provider: "neutral",
                         content: [["type": "text", "text": text]], text: text)
        items = app.store.items(conversationId)
        isWorking = true

        task = Task {
            await runAgent(client)
            streamingText = ""
            activity = nil
            isWorking = false
            items = app.store.items(conversationId)
            app.reloadLessons()
        }
    }

    func stop() {
        task?.cancel()
    }

    private func runAgent(_ client: any ModelClient) async {
        let tools = TutorTools(workspace: app.workspace, cards: app.cards,
                               language: app.language?.name, conversationId: conversationId)

        for _ in 0..<Self.maxToolRounds {
            activity = "Thinking…"
            streamingText = ""
            let result: TurnResult
            do {
                result = try await client.turn(
                    system: system,
                    history: app.store.storedMessages(conversationId)
                ) { [weak self] delta in
                    self?.streamingText += delta
                    self?.activity = nil
                } onOutage: { [weak self] in
                    // The retry starts the turn over, so drop what the failed attempt showed.
                    self?.streamingText = ""
                    self?.activity = "Reconnecting…"
                }
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription }
                return
            }

            switch result.stopReason {
            case .refusal:
                // The whole chain declined (fallbacks included). Discard the partial reply.
                error = "Tomo can't help with that one. Try asking another way."
                return
            case .maxTokens:
                // A cut-off turn may hold a half-written tool call: keep only its text, run nothing.
                if !result.text.isBlank { saveAssistant(client.textOnly(result.text), client, text: result.text) }
                error = "The reply was cut off."
                return
            case .endTurn, .toolUse:
                break
            }

            if !result.stored.isEmpty { saveAssistant(result.stored, client, text: result.text) }
            streamingText = ""
            guard result.stopReason == .toolUse, !result.toolCalls.isEmpty else { return }

            var outputs: [ToolOutput] = []
            for call in result.toolCalls {
                activity = TutorTools.activity(for: call.name)
                if let raw = call.invalidRaw {
                    outputs.append(ToolOutput(call: call, text: "Your input was not valid JSON, so the tool did not run. Raw input:\n\(raw)", isError: true))
                } else {
                    let (text, isError) = tools.run(name: call.name, input: call.input)
                    outputs.append(ToolOutput(call: call, text: text, isError: isError))
                }
            }
            app.store.append(conversationId, role: "user", kind: "tool", provider: client.provider.rawValue,
                             content: client.toolResults(outputs), text: "")
            app.reloadLessons()
        }
    }

    private func saveAssistant(_ content: [[String: Any]], _ client: any ModelClient, text: String) {
        app.store.append(conversationId, role: "assistant", kind: "chat", provider: client.provider.rawValue,
                         content: content, text: text)
        items = app.store.items(conversationId)
    }
}
