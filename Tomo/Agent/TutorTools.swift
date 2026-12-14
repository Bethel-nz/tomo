import Foundation

/// The agent's tools: four over its notes workspace, and one that gives the learner a flashcard.
/// No code sandbox.
struct TutorTools {
    let workspace: Workspace
    let cards: CardStore
    let language: String?
    let conversationId: Int64

    static let definitions: [[String: Any]] = [
        tool("read_file",
             "Read one file from your notes workspace. Paths are absolute, like /learner/profile.md.",
             ["path": ["type": "string", "description": "Absolute path, e.g. /learner/weak-spots.md"]],
             required: ["path"]),
        tool("write_file",
             "Create or overwrite a file with its complete new contents. Use this to keep the learner profile, weak spots, lessons and journal current. Always send the whole file, not a diff.",
             ["path": ["type": "string", "description": "Absolute path, e.g. /learner/weak-spots.md"],
              "content": ["type": "string", "description": "The full file contents (Markdown)."]],
             required: ["path", "content"]),
        tool("list_files",
             "List files in the workspace, optionally only those under a folder prefix like /lessons/.",
             ["prefix": ["type": "string", "description": "Folder prefix. Omit to list everything."]],
             required: []),
        tool("search_files",
             "Full-text search across every file. Returns matching paths with a short snippet. Works in any language.",
             ["query": ["type": "string", "description": "Words to look for, in any language or script."]],
             required: ["query"]),
        tool("add_flashcard",
             "Give the learner a flashcard for a word or phrase worth keeping. It appears in the chat, where they can tap it to reveal the meaning, and stays in their deck. Use it sparingly: a few per chat, for items they just met or keep getting wrong.",
             ["front": ["type": "string", "description": "The word or short phrase in the language being learned, in its own script."],
              "back": ["type": "string", "description": "Its meaning in the learner's language, short."],
              "note": ["type": "string", "description": "Optional: a pronunciation or a one-line usage hint."]],
             required: ["front", "back"]),
    ]

    /// The same tools in Chat Completions shape.
    static let openAIDefinitions: [[String: Any]] = definitions.map { tool in
        ["type": "function",
         "function": ["name": tool["name"] ?? "",
                      "description": tool["description"] ?? "",
                      "parameters": tool["input_schema"] ?? [:]] as [String: Any]]
    }

    private static func tool(_ name: String, _ description: String, _ properties: [String: Any], required: [String]) -> [String: Any] {
        [
            "name": name,
            "description": description,
            "eager_input_streaming": true,
            "input_schema": [
                "type": "object",
                "properties": properties,
                "required": required,
            ] as [String: Any],
        ]
    }

    /// Runs one tool call. Returns the result text and whether it is an error.
    func run(name: String, input: [String: Any]) -> (String, Bool) {
        func string(_ key: String) -> String? { input[key] as? String }
        do {
            switch name {
            case "read_file":
                guard let path = string("path") else { return ("Missing string field: path", true) }
                return (try workspace.read(path), false)

            case "write_file":
                guard let path = string("path"), let content = string("content") else {
                    return ("write_file needs string fields path and content.", true)
                }
                guard content.count <= 40_000 else { return ("File too large. Keep notes under 40,000 characters.", true) }
                let saved = try workspace.write(path, content: content)
                return ("Saved \(saved) (\(content.count) characters).", false)

            case "list_files":
                let files = try workspace.list(prefix: string("prefix"))
                if files.isEmpty { return ("No files.", false) }
                return (files.map { "\($0.path)  (\($0.content.count) chars)" }.joined(separator: "\n"), false)

            case "search_files":
                guard let query = string("query") else { return ("Missing string field: query", true) }
                let hits = try workspace.search(query)
                if hits.isEmpty { return ("No matches for “\(query)”.", false) }
                return (hits.map { "\($0.path): \($0.snippet)" }.joined(separator: "\n"), false)

            case "add_flashcard":
                guard let front = string("front")?.trimmingCharacters(in: .whitespacesAndNewlines), !front.isEmpty,
                      let back = string("back")?.trimmingCharacters(in: .whitespacesAndNewlines), !back.isEmpty else {
                    return ("add_flashcard needs non-empty string fields front and back.", true)
                }
                guard front.count <= 120, back.count <= 200 else { return ("Keep cards short: one word or phrase.", true) }
                let note = string("note").flatMap { $0.isBlank ? nil : $0 }
                let added = try cards.add(front: front, back: back, note: note, language: language, conversationId: conversationId)
                return (added.isNew ? "Card added to the learner's deck." : "They already have a card for “\(front)”; it is shown again.", false)

            default:
                return ("Unknown tool: \(name)", true)
            }
        } catch {
            return (error.localizedDescription, true)
        }
    }

    static func activity(for name: String) -> String {
        switch name {
        case "read_file": "Reading notes…"
        case "write_file": "Updating notes…"
        case "search_files": "Searching notes…"
        case "add_flashcard": "Making a card…"
        default: "Looking through notes…"
        }
    }
}
