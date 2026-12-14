import SwiftUI

/// The search pill grown into a glass panel over the blurred home screen.
/// Searches the agent's files (FTS5) and past chats.
struct SearchPanel: View {
    @Environment(AppModel.self) private var app
    let onClose: () -> Void
    let onOpenFile: (WorkspaceFile) -> Void
    let onOpenChat: (Int64) -> Void

    @State private var query = ""
    @State private var fileHits: [FileHit] = []
    @State private var chatHits: [MessageHit] = []
    @FocusState private var focused: Bool
    @State private var resultsHeight: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search notes and chats", text: $query)
                    .focused($focused)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                Button("Cancel", action: onClose)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 18)
            .frame(height: 50)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    if query.trimmingCharacters(in: .whitespaces).isEmpty {
                        recentFiles
                    } else if fileHits.isEmpty && chatHits.isEmpty {
                        Text("Nothing found for “\(query)”.")
                            .font(.subheadline).foregroundStyle(.secondary)
                            .padding(18)
                    } else {
                        if !fileHits.isEmpty { section("Notes") }
                        ForEach(fileHits.filter { NoteDisplay.isVisible($0.path) }) { hit in
                            row(icon: "doc.text", title: NoteDisplay.title(path: hit.path, content: app.workspace.all().first { $0.path == hit.path }?.content),
                                detail: hit.snippet.replacingOccurrences(of: "# ", with: "")) {
                                if let file = app.workspace.all().first(where: { $0.path == hit.path }) {
                                    onOpenFile(file)
                                }
                            }
                        }
                        if !chatHits.isEmpty { section("Chats") }
                        ForEach(chatHits) { hit in
                            row(icon: "bubble.left", title: hit.title, detail: hit.text) {
                                onOpenChat(hit.conversationId)
                            }
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 12)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { resultsHeight = $0 }
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollBounceBehavior(.basedOnSize)
            // The panel hugs its results, growing and shrinking as they change, up to a cap.
            .frame(height: min(resultsHeight, 460))
            .animation(.spring(response: 0.38, dampingFraction: 0.86), value: resultsHeight)
        }
        .task(id: query) {
            fileHits = (try? app.workspace.search(query)) ?? []
            chatHits = app.store.searchMessages(query)
        }
        .onAppear { focused = true }
    }

    private var recentFiles: some View {
        VStack(alignment: .leading, spacing: 4) {
            section("Tomo's notes")
            ForEach(app.workspace.all().filter { NoteDisplay.isVisible($0.path) }.sorted { $0.updatedAt > $1.updatedAt }.prefix(6)) { file in
                row(icon: "doc.text", title: NoteDisplay.title(file),
                    detail: NoteDisplay.summary(file)) {
                    onOpenFile(file)
                }
            }
        }
    }

    /// First line of real content: skips the `# Title` and `status:` lines.
    static func summary(of content: String) -> String {
        content.split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty && !$0.hasPrefix("#") && !$0.lowercased().hasPrefix("status:") } ?? ""
    }

    private func section(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .padding(.top, 10)
    }

    private func row(icon: String, title: String, detail: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: icon)
                    .font(.subheadline)
                    .frame(width: 32, height: 32)
                    .background(.white.opacity(0.08), in: .rect(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.weight(.medium)).lineLimit(1)
                    if !detail.isEmpty {
                        Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
