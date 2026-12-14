import Foundation

/// The agent's four file tools over the SQLite workspace. No code sandbox.
struct TutorTools {
    let workspace: Workspace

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
             "Full-text search across every file. Returns matching paths with a short snippet. Works for Japanese and English.",
             ["query": ["type": "string", "description": "Words or kana to look for."]],
             required: ["query"]),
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
        default: "Looking through notes…"
        }
    }
}
