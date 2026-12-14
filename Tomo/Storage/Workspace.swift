import Foundation
import GRDB

struct WorkspaceFile: Identifiable, Hashable {
    let path: String
    let content: String
    let updatedAt: Date
    var id: String { path }
    var name: String { String(path.split(separator: "/").last ?? "") }
}

struct FileHit: Identifiable, Hashable {
    let path: String
    let snippet: String
    var id: String { path }
}

struct Lesson: Identifiable, Hashable {
    enum Status: String { case done, current, locked }
    let path: String
    let title: String
    let status: Status
    var id: String { path }
}

enum WorkspaceError: LocalizedError {
    case badPath(String)
    case notFound(String)

    var errorDescription: String? {
        switch self {
        case .badPath(let p): "Invalid path: \(p). Use absolute paths like /learner/profile.md."
        case .notFound(let p): "No such file: \(p)"
        }
    }
}

/// The agent's virtual file system: one SQLite table of paths and contents, indexed with FTS5.
final class Workspace {
    private let db: DatabaseQueue

    init(db: DatabaseQueue) {
        self.db = db
    }

    static func normalize(_ raw: String) throws -> String {
        var path = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if !path.hasPrefix("/") { path = "/" + path }
        let parts = path.split(separator: "/", omittingEmptySubsequences: true)
        if parts.isEmpty || parts.contains(where: { $0 == ".." || $0 == "." }) {
            throw WorkspaceError.badPath(raw)
        }
        return "/" + parts.joined(separator: "/")
    }

    func read(_ rawPath: String) throws -> String {
        let path = try Self.normalize(rawPath)
        let content = try db.read { db in
            try String.fetchOne(db, sql: "SELECT content FROM files WHERE path = ?", arguments: [path])
        }
        guard let content else { throw WorkspaceError.notFound(path) }
        return content
    }

    @discardableResult
    func write(_ rawPath: String, content: String) throws -> String {
        let path = try Self.normalize(rawPath)
        try db.write { db in
            try db.execute(sql: """
                INSERT INTO files(path, content, updatedAt) VALUES (?, ?, ?)
                ON CONFLICT(path) DO UPDATE SET content = excluded.content, updatedAt = excluded.updatedAt
                """, arguments: [path, content, Date().timeIntervalSince1970])
        }
        return path
    }

    /// Removes every file under a folder, like `/lessons/`.
    func deleteAll(prefix rawPrefix: String) throws {
        let prefix = try Self.normalize(rawPrefix) + "/"
        try db.write { db in
            try db.execute(sql: "DELETE FROM files WHERE path LIKE ? ESCAPE '\\'",
                           arguments: [Self.escapeLike(prefix) + "%"])
        }
    }

    func list(prefix rawPrefix: String? = nil) throws -> [WorkspaceFile] {
        var prefix = rawPrefix?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "/"
        if !prefix.hasPrefix("/") { prefix = "/" + prefix }
        let pattern = Self.escapeLike(prefix) + "%"
        return try db.read { db in
            try Row.fetchAll(db, sql: """
                SELECT path, content, updatedAt FROM files
                WHERE path LIKE ? ESCAPE '\\' ORDER BY path
                """, arguments: [pattern])
        }.map(Self.file)
    }

    func all() -> [WorkspaceFile] {
        (try? list()) ?? []
    }

    /// Full-text search. FTS5 trigram needs 3+ characters per term; shorter queries
    /// (common for languages written without spaces, like "あい") fall back to a LIKE scan.
    func search(_ query: String, limit: Int = 20) throws -> [FileHit] {
        let terms = query.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !terms.isEmpty else { return [] }

        if terms.allSatisfy({ $0.count >= 3 }) {
            let match = terms.map { "\"" + $0.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
                .joined(separator: " ")
            return try db.read { db in
                try Row.fetchAll(db, sql: """
                    SELECT files.path AS path,
                           snippet(files_fts, 1, '', '', '…', 16) AS snippet
                    FROM files_fts JOIN files ON files.rowid = files_fts.rowid
                    WHERE files_fts MATCH ?
                    ORDER BY rank LIMIT ?
                    """, arguments: [match, limit])
            }.map { FileHit(path: $0["path"], snippet: $0["snippet"]) }
        }

        var sql = "SELECT path, content, updatedAt FROM files WHERE 1"
        var args: [DatabaseValueConvertible] = []
        for term in terms {
            sql += " AND (content LIKE ? ESCAPE '\\' OR path LIKE ? ESCAPE '\\')"
            let like = "%" + Self.escapeLike(term) + "%"
            args += [like, like]
        }
        sql += " ORDER BY updatedAt DESC LIMIT \(limit)"
        let files = try db.read { db in
            try Row.fetchAll(db, sql: sql, arguments: StatementArguments(args))
        }.map(Self.file)
        return files.map { FileHit(path: $0.path, snippet: Self.excerpt($0.content, around: terms[0])) }
    }

    // MARK: Lessons (the home screen path is just /lessons/*.md)

    func lessons() -> [Lesson] {
        ((try? list(prefix: "/lessons/")) ?? [])
            .filter { $0.path.hasSuffix(".md") }
            .map { Self.lesson(from: $0) }
    }

    static func lesson(from file: WorkspaceFile) -> Lesson {
        var title = file.name.replacingOccurrences(of: ".md", with: "")
        var status = Lesson.Status.locked
        for line in file.content.split(separator: "\n").prefix(6) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("# ") {
                title = String(trimmed.dropFirst(2))
            } else if trimmed.lowercased().hasPrefix("status:") {
                let value = trimmed.dropFirst(7).trimmingCharacters(in: .whitespaces).lowercased()
                status = Lesson.Status(rawValue: value) ?? .locked
            }
        }
        return Lesson(path: file.path, title: title, status: status)
    }

    // MARK: Helpers

    private static func file(_ row: Row) -> WorkspaceFile {
        WorkspaceFile(
            path: row["path"], content: row["content"],
            updatedAt: Date(timeIntervalSince1970: row["updatedAt"]))
    }

    static func escapeLike(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "%", with: "\\%")
            .replacingOccurrences(of: "_", with: "\\_")
    }

    static func excerpt(_ text: String, around term: String, radius: Int = 40) -> String {
        let flat = text.replacingOccurrences(of: "\n", with: " ")
        guard let range = flat.range(of: term, options: .caseInsensitive) else {
            return String(flat.prefix(radius * 2))
        }
        let start = flat.index(range.lowerBound, offsetBy: -radius, limitedBy: flat.startIndex) ?? flat.startIndex
        let end = flat.index(range.upperBound, offsetBy: radius, limitedBy: flat.endIndex) ?? flat.endIndex
        return (start > flat.startIndex ? "…" : "") + flat[start..<end] + (end < flat.endIndex ? "…" : "")
    }
}
