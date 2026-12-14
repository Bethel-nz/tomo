import Foundation
import GRDB

struct ConversationSummary: Identifiable, Hashable {
    let id: Int64
    let title: String
    let lessonPath: String?
    let updatedAt: Date
    let preview: String
}

struct Conversation {
    let id: Int64
    let title: String
    let lessonPath: String?
    let system: String
}

struct MessageHit: Identifiable, Hashable {
    let id: Int64
    let conversationId: Int64
    let title: String
    let text: String
}

/// One stored message, in the format of the provider that produced it.
struct StoredMessage {
    let id: Int64
    let role: String
    let kind: String
    let provider: String
    let content: [[String: Any]]
    let text: String

    /// The learner's own words: the same for every provider.
    var isUserText: Bool { role == "user" && kind == "chat" }
}

/// One visible row in a chat.
struct ChatItem: Identifiable, Hashable {
    let id: Int64
    let role: String
    let text: String
    /// Short notes about what the agent did with its files, e.g. "Updated weak-spots.md".
    let actions: [String]
}

/// Chat history in SQLite.
final class ChatStore {
    private let db: DatabaseQueue

    init(db: DatabaseQueue) {
        self.db = db
    }

    func createConversation(title: String, lessonPath: String?, system: String) -> Int64 {
        let now = Date().timeIntervalSince1970
        return (try? db.write { db -> Int64 in
            try db.execute(sql: """
                INSERT INTO conversations(title, lessonPath, system, createdAt, updatedAt)
                VALUES (?, ?, ?, ?, ?)
                """, arguments: [title, lessonPath, system, now, now])
            return db.lastInsertedRowID
        }) ?? 0
    }

    func conversation(_ id: Int64) -> Conversation? {
        try? db.read { db in
            try Row.fetchOne(db, sql: "SELECT * FROM conversations WHERE id = ?", arguments: [id])
        }.map { Conversation(id: $0["id"], title: $0["title"], lessonPath: $0["lessonPath"], system: $0["system"]) }
    }

    /// Most recent chat for a lesson (or for free talk when lessonPath is nil).
    func latestConversation(lessonPath: String?) -> Int64? {
        try? db.read { db in
            if let lessonPath {
                return try Int64.fetchOne(db, sql: """
                    SELECT id FROM conversations WHERE lessonPath = ? ORDER BY updatedAt DESC LIMIT 1
                    """, arguments: [lessonPath])
            }
            return try Int64.fetchOne(db, sql: """
                SELECT id FROM conversations WHERE lessonPath IS NULL ORDER BY updatedAt DESC LIMIT 1
                """)
        }
    }

    func conversations() -> [ConversationSummary] {
        ((try? db.read { db in
            try Row.fetchAll(db, sql: """
                SELECT c.id, c.title, c.lessonPath, c.updatedAt,
                       COALESCE((SELECT text FROM messages m
                                 WHERE m.conversationId = c.id AND m.kind = 'chat' AND m.text != ''
                                 ORDER BY m.id DESC LIMIT 1), '') AS preview
                FROM conversations c
                WHERE EXISTS (SELECT 1 FROM messages m WHERE m.conversationId = c.id)
                ORDER BY c.updatedAt DESC
                """)
        }) ?? []).map {
            ConversationSummary(
                id: $0["id"], title: $0["title"], lessonPath: $0["lessonPath"],
                updatedAt: Date(timeIntervalSince1970: $0["updatedAt"]), preview: $0["preview"])
        }
    }

    func append(_ conversationId: Int64, role: String, kind: String, provider: String,
                content: [[String: Any]], text: String) {
        let now = Date().timeIntervalSince1970
        try? db.write { db in
            try db.execute(sql: """
                INSERT INTO messages(conversationId, role, kind, provider, content, text, createdAt)
                VALUES (?, ?, ?, ?, ?, ?, ?)
                """, arguments: [conversationId, role, kind, provider, JSON.string(content), text, now])
            try db.execute(sql: "UPDATE conversations SET updatedAt = ? WHERE id = ?",
                           arguments: [now, conversationId])
        }
    }

    func storedMessages(_ conversationId: Int64) -> [StoredMessage] {
        rows(conversationId).map {
            StoredMessage(id: $0["id"], role: $0["role"], kind: $0["kind"], provider: $0["provider"],
                          content: JSON.blocks($0["content"]), text: $0["text"])
        }
    }

    func items(_ conversationId: Int64) -> [ChatItem] {
        storedMessages(conversationId).compactMap { message in
            guard message.kind == "chat" else { return nil }
            let actions = message.role == "assistant" ? Self.actions(message) : []
            if message.text.isEmpty && actions.isEmpty { return nil }
            return ChatItem(id: message.id, role: message.role, text: message.text, actions: actions)
        }
    }

    func searchMessages(_ query: String, limit: Int = 20) -> [MessageHit] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return [] }
        return ((try? db.read { db in
            try Row.fetchAll(db, sql: """
                SELECT m.id, m.conversationId, m.text, c.title
                FROM messages m JOIN conversations c ON c.id = m.conversationId
                WHERE m.kind = 'chat' AND m.text LIKE ? ESCAPE '\\'
                ORDER BY m.id DESC LIMIT ?
                """, arguments: ["%" + Workspace.escapeLike(q) + "%", limit])
        }) ?? []).map {
            MessageHit(id: $0["id"], conversationId: $0["conversationId"], title: $0["title"],
                       text: Workspace.excerpt($0["text"], around: q))
        }
    }

    private func rows(_ conversationId: Int64) -> [Row] {
        (try? db.read { db in
            try Row.fetchAll(db, sql: "SELECT * FROM messages WHERE conversationId = ? ORDER BY id",
                             arguments: [conversationId])
        }) ?? []
    }

    /// What the agent did with its files in this turn, whichever provider it ran on.
    static func actions(_ message: StoredMessage) -> [String] {
        if message.provider == Provider.anthropic.rawValue {
            return message.content
                .filter { $0["type"] as? String == "tool_use" }
                .compactMap { action(name: $0["name"] as? String, input: $0["input"] as? [String: Any] ?? [:]) }
        }
        return (message.content.first?["tool_calls"] as? [[String: Any]] ?? []).compactMap { call in
            let function = call["function"] as? [String: Any] ?? [:]
            return action(name: function["name"] as? String,
                          input: History.parseObject(function["arguments"] as? String) ?? [:])
        }
    }

    static func action(name: String?, input: [String: Any]) -> String? {
        let file = (input["path"] as? String).map { String($0.split(separator: "/").last ?? "") } ?? ""
        switch name {
        case "read_file": return "Read \(file)"
        case "write_file": return "Updated \(file)"
        case "list_files": return "Listed \((input["prefix"] as? String) ?? "/")"
        case "search_files": return "Searched “\((input["query"] as? String) ?? "")”"
        default: return nil
        }
    }
}
