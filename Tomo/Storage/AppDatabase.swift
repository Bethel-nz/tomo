import Foundation
import GRDB

/// One SQLite file holds everything: the agent's workspace (files + FTS5 index) and chat history.
/// The API key is never stored here; it lives in the Keychain.
final class AppDatabase {
    let queue: DatabaseQueue

    init(path: String? = nil) throws {
        let dbPath: String
        if let path {
            dbPath = path
        } else {
            let dir = try FileManager.default.url(
                for: .applicationSupportDirectory, in: .userDomainMask,
                appropriateFor: nil, create: true)
            dbPath = dir.appendingPathComponent("tomo.sqlite").path
        }
        var config = Configuration()
        config.foreignKeysEnabled = true
        queue = try DatabaseQueue(path: dbPath, configuration: config)
        try Self.migrator.migrate(queue)
    }

    private static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1") { db in
            // Workspace: one table of paths and contents.
            try db.execute(sql: """
                CREATE TABLE files (
                    path TEXT PRIMARY KEY NOT NULL,
                    content TEXT NOT NULL,
                    updatedAt DOUBLE NOT NULL
                );

                -- Trigram tokenizer: substring search that works for Japanese as well as English.
                CREATE VIRTUAL TABLE files_fts USING fts5(
                    path, content,
                    content='files', content_rowid='rowid',
                    tokenize='trigram'
                );

                CREATE TRIGGER files_ai AFTER INSERT ON files BEGIN
                    INSERT INTO files_fts(rowid, path, content) VALUES (new.rowid, new.path, new.content);
                END;
                CREATE TRIGGER files_ad AFTER DELETE ON files BEGIN
                    INSERT INTO files_fts(files_fts, rowid, path, content) VALUES ('delete', old.rowid, old.path, old.content);
                END;
                CREATE TRIGGER files_au AFTER UPDATE ON files BEGIN
                    INSERT INTO files_fts(files_fts, rowid, path, content) VALUES ('delete', old.rowid, old.path, old.content);
                    INSERT INTO files_fts(rowid, path, content) VALUES (new.rowid, new.path, new.content);
                END;

                -- Chat history. `system` is the prompt frozen when the chat started
                -- (with the agent's notes inlined), so every later request shares a cacheable prefix.
                CREATE TABLE conversations (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    title TEXT NOT NULL,
                    lessonPath TEXT,
                    system TEXT NOT NULL,
                    createdAt DOUBLE NOT NULL,
                    updatedAt DOUBLE NOT NULL
                );

                -- `content` is the exact JSON array of API content blocks, replayed unchanged.
                -- `text` is the display text. kind = 'chat' (shown) or 'tool' (tool results, hidden).
                CREATE TABLE messages (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    conversationId INTEGER NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
                    role TEXT NOT NULL,
                    kind TEXT NOT NULL,
                    content TEXT NOT NULL,
                    text TEXT NOT NULL,
                    createdAt DOUBLE NOT NULL
                );
                CREATE INDEX messages_conversation ON messages(conversationId, id);
                """)
        }
        migrator.registerMigration("v2-providers") { db in
            // Which provider produced each message, so it can be replayed to that provider unchanged
            // and converted for any other. 'neutral' = the learner's own text.
            try db.execute(sql: "ALTER TABLE messages ADD COLUMN provider TEXT NOT NULL DEFAULT 'anthropic'")
        }
        migrator.registerMigration("v3-cards") { db in
            // Flashcards Tomo adds mid-chat. The front is in the language being learned.
            try db.execute(sql: """
                CREATE TABLE cards (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    front TEXT NOT NULL,
                    back TEXT NOT NULL,
                    note TEXT,
                    language TEXT,
                    conversationId INTEGER REFERENCES conversations(id) ON DELETE SET NULL,
                    createdAt DOUBLE NOT NULL
                );
                CREATE INDEX cards_language ON cards(language, id);
                """)
        }
        return migrator
    }
}

enum JSON {
    static func string(_ object: Any) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: object),
              let string = String(data: data, encoding: .utf8) else { return "[]" }
        return string
    }

    static func blocks(_ string: String) -> [[String: Any]] {
        (try? JSONSerialization.jsonObject(with: Data(string.utf8))) as? [[String: Any]] ?? []
    }
}
