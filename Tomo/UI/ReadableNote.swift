import SwiftUI

/// Tomo's notes as a learner sees them: friendly titles instead of file paths, and readable text
/// instead of raw Markdown. The lines that are only instructions for Tomo stay hidden.
enum NoteDisplay {
    enum Group: Int, Comparable {
        case aboutYou, path, journal, other
        static func < (a: Group, b: Group) -> Bool { a.rawValue < b.rawValue }

        var title: String {
            switch self {
            case .aboutYou: "About you"
            case .path: "Your path"
            case .journal: "Journal"
            case .other: "Other notes"
            }
        }
    }

    /// Other languages' paused paths are the app's bookkeeping, not something to read.
    static func isVisible(_ path: String) -> Bool {
        !path.hasPrefix("/courses/")
    }

    static func group(_ path: String) -> Group {
        if path.hasPrefix("/learner/") { return .aboutYou }
        if path.hasPrefix("/lessons/") { return .path }
        if path.hasPrefix("/journal/") { return .journal }
        return .other
    }

    static func title(_ file: WorkspaceFile) -> String {
        title(path: file.path, content: file.content)
    }

    static func title(path: String, content: String?) -> String {
        if path == "/learner/profile.md" { return "About you" }
        if path == "/learner/weak-spots.md" { return "Things to work on" }
        if path.hasPrefix("/journal/") {
            let stem = path.split(separator: "/").last.map { String($0.dropLast(3)) } ?? ""
            if let date = try? Date(stem, strategy: .iso8601.year().month().day()) {
                return date.formatted(.dateTime.weekday(.wide).day().month(.wide))
            }
        }
        if let heading = content?.split(separator: "\n").first(where: { $0.hasPrefix("# ") }) {
            let text = heading.dropFirst(2).trimmingCharacters(in: .whitespaces)
            if !text.isEmpty && text.lowercased() != "learner profile" && text.lowercased() != "weak spots" { return text }
        }
        // Last resort: the file name, made readable.
        let stem = path.split(separator: "/").last.map { String($0) } ?? path
        let words = stem.replacingOccurrences(of: ".md", with: "")
            .replacingOccurrences(of: #"^\d+-"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: "-", with: " ")
        return words.prefix(1).uppercased() + words.dropFirst()
    }

    /// One readable line for a list row.
    static func summary(_ file: WorkspaceFile) -> String {
        if file.path.hasPrefix("/lessons/") {
            switch Workspace.lesson(from: file).status {
            case .done: return "Done"
            case .current: return "Up next"
            case .locked: return "Coming up"
            }
        }
        return blocks(path: file.path, content: file.content).lazy.compactMap { block -> String? in
            switch block {
            case .fact(let key, let value): return "\(key): \(value)"
            case .bullet(let text), .paragraph(let text): return text
            case .heading: return nil
            }
        }.first.map { String($0.markdown.characters) } ?? ""
    }

    // MARK: Reading a note

    enum Block: Hashable {
        case heading(String)
        case fact(key: String, value: String)
        case bullet(String)
        case paragraph(String)
    }

    /// Profile keys, as the learner would put them.
    private static let factNames = [
        "How they like to learn": "How you like to learn",
        "Native language": "Your language",
        "Daily time": "Each day",
    ]

    static func blocks(path: String, content: String) -> [Block] {
        let isProfile = path == "/learner/profile.md"
        var result: [Block] = []
        var sawTitle = false
        for raw in content.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            if line.hasPrefix("#") {
                let text = line.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces)
                // The first heading is the note's title, already shown above it.
                if !sawTitle { sawTitle = true; continue }
                if !text.isEmpty { result.append(.heading(text)) }
                continue
            }
            if line.lowercased().hasPrefix("status:") { continue }
            if isInstruction(line) { continue }
            if line.hasPrefix("- ") || line.hasPrefix("* ") {
                let item = String(line.dropFirst(2))
                if isProfile, let colon = item.firstIndex(of: ":") {
                    let key = String(item[..<colon]).trimmingCharacters(in: .whitespaces)
                    if key.lowercased().hasPrefix("note for tomo") { continue }
                    let value = cleanValue(String(item[item.index(after: colon)...]))
                    result.append(.fact(key: factNames[key] ?? key, value: value))
                } else {
                    result.append(.bullet(item))
                }
                continue
            }
            result.append(.paragraph(line))
        }
        return result
    }

    /// Lines written as guidance for Tomo, not for the learner.
    private static func isInstruction(_ line: String) -> Bool {
        let lower = line.lowercased()
        return lower.hasPrefix("tomo keeps this current")
            || lower.hasPrefix("nothing yet. each entry")
            || lower.hasPrefix("remove an entry once")
    }

    private static func cleanValue(_ raw: String) -> String {
        var value = raw.trimmingCharacters(in: .whitespaces)
        // Drop bookkeeping in brackets, like "(self-reported during setup, confirm in the first chat)".
        value = value.replacingOccurrences(of: #"\s*\((self-reported|corrected)[^)]*\)"#, with: "", options: .regularExpression)
        if value.isEmpty || value.lowercased().hasPrefix("unknown") || value.lowercased() == "not chosen yet" {
            return "Tomo will find out"
        }
        return value.prefix(1).uppercased() + value.dropFirst()
    }
}

/// A note, laid out as text to read.
struct ReadableNote: View {
    let file: WorkspaceFile

    private var blocks: [NoteDisplay.Block] { NoteDisplay.blocks(path: file.path, content: file.content) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(NoteDisplay.title(file))
                    .font(.system(size: 28, weight: .bold))
                    .tracking(-0.5)
                    .accessibilityAddTraits(.isHeader)
                Text("Updated \(file.updatedAt.formatted(.relative(presentation: .named)))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 6)

                if blocks.isEmpty {
                    Text(file.path == "/learner/weak-spots.md"
                         ? "Nothing to work on yet. When something keeps tripping you up, Tomo notes it here."
                         : "Nothing here yet.")
                        .foregroundStyle(.secondary)
                }
                ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                    view(block)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func view(_ block: NoteDisplay.Block) -> some View {
        switch block {
        case .heading(let text):
            Text(text.markdown).font(.headline).padding(.top, 8)
        case .fact(let key, let value):
            VStack(alignment: .leading, spacing: 3) {
                Text(key).font(.subheadline).foregroundStyle(.secondary)
                Text(value.markdown).font(.body)
            }
        case .bullet(let text):
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Circle().fill(Theme.accent).frame(width: 5, height: 5)
                Text(text.markdown).fixedSize(horizontal: false, vertical: true)
            }
        case .paragraph(let text):
            Text(text.markdown).fixedSize(horizontal: false, vertical: true)
        }
    }
}
