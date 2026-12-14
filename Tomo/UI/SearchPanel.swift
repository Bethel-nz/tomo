import SwiftUI

/// The search card. At rest it is the pill on the home screen; pulled down, it grows over the
/// top of the panel, which is already laid out inside it and clipped; opened, it unclips to its
/// full height and the field takes focus. It is one view throughout, so nothing swaps in.
/// Searches the agent's files (FTS5) and past chats.
struct SearchPanel: View {
    @Environment(AppModel.self) private var app
    /// Open: the field is live and the card shows all of its results.
    let active: Bool
    /// While closed, how tall the card is: the pill's 44 at rest, more while home is pulled down.
    var reveal: CGFloat = 44
    var cornerRadius: CGFloat = 28
    let onOpen: () -> Void
    let onClose: () -> Void
    let onOpenFile: (WorkspaceFile) -> Void
    let onOpenChat: (Int64) -> Void

    @State private var query = ""
    @State private var fileHits: [FileHit] = []
    @State private var chatHits: [MessageHit] = []
    @State private var recent: [WorkspaceFile] = []
    @FocusState private var focused: Bool
    @State private var resultsHeight: CGFloat = 0

    private let headerHeight: CGFloat = 44
    private var fullHeight: CGFloat { headerHeight + min(resultsHeight, 460) }

    var body: some View {
        VStack(spacing: 0) {
            header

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
            .allowsHitTesting(active)
            .accessibilityHidden(!active)
        }
        // Closed, the card shows only as much of the panel as it has grown to; the rest is cut off,
        // not squeezed, so the rows sit still while the edge passes over them.
        .frame(height: active ? fullHeight : min(reveal, fullHeight), alignment: .top)
        .clipShape(.rect(cornerRadius: cornerRadius))
        .task(id: query) {
            fileHits = (try? app.workspace.search(query)) ?? []
            chatHits = app.store.searchMessages(query)
        }
        .onAppear {
            loadRecent()
            if active { focused = true }
        }
        // Read the notes once a pull starts, not on every frame of it.
        .onChange(of: reveal > headerHeight) { _, pulling in
            if pulling { loadRecent() }
        }
        .onChange(of: active) { _, on in
            focused = on
            if !on { query = "" }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search notes and chats", text: $query)
                .focused($focused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .allowsHitTesting(active)
                .accessibilityHidden(!active)
            if active {
                Button("Cancel", action: onClose)
                    .foregroundStyle(.secondary)
                    .transition(.opacity)
            }
        }
        .font(.subheadline)
        .padding(.horizontal, 16)
        .frame(height: headerHeight)
        .overlay {
            // Closed, the whole pill is the button that opens search.
            if !active {
                Button(action: onOpen) {
                    Color.clear.contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Search notes and chats")
            }
        }
    }

    private func loadRecent() {
        recent = Array(app.workspace.all()
            .filter { NoteDisplay.isVisible($0.path) }
            .sorted { $0.updatedAt > $1.updatedAt }
            .prefix(6))
    }

    private var recentFiles: some View {
        VStack(alignment: .leading, spacing: 4) {
            section("Tomo's notes")
            ForEach(recent) { file in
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
