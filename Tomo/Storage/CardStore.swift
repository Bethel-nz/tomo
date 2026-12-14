import Foundation
import GRDB

/// A word or phrase the learner earned in a chat. The front is in the language they're learning.
struct Flashcard: Identifiable, Hashable {
    let id: Int64
    let front: String
    let back: String
    let note: String?
}

/// The learner's deck. Tomo adds to it mid-chat with the add_flashcard tool.
final class CardStore {
    private let db: DatabaseQueue

    init(db: DatabaseQueue) {
        self.db = db
    }

    /// Adds a card unless one with the same front already exists for this language. Returns its id.
    @discardableResult
    func add(front: String, back: String, note: String?, language: String?, conversationId: Int64?) throws -> (id: Int64, isNew: Bool) {
        try db.write { db in
            if let existing = try Int64.fetchOne(db, sql: """
                SELECT id FROM cards WHERE front = ? COLLATE NOCASE AND language IS ?
                """, arguments: [front, language]) {
                return (existing, false)
            }
            try db.execute(sql: """
                INSERT INTO cards(front, back, note, language, conversationId, createdAt)
                VALUES (?, ?, ?, ?, ?, ?)
                """, arguments: [front, back, note, language, conversationId, Date().timeIntervalSince1970])
            return (db.lastInsertedRowID, true)
        }
    }

    /// Newest first. With a language, only that language's cards.
    func all(language: String?) -> [Flashcard] {
        (try? db.read { db in
            try Row.fetchAll(db, sql: """
                SELECT id, front, back, note FROM cards
                WHERE ? IS NULL OR language = ?
                ORDER BY id DESC
                """, arguments: [language, language])
        }.map { Flashcard(id: $0["id"], front: $0["front"], back: $0["back"], note: $0["note"]) }) ?? []
    }

    func delete(_ id: Int64) {
        _ = try? db.write { db in try db.execute(sql: "DELETE FROM cards WHERE id = ?", arguments: [id]) }
    }
}
