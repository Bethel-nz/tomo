import SwiftUI

/// Tomo's notes, titled and grouped the way a learner thinks of them, and past chats.
struct NotebookView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var tab = 0

    var body: some View {
        NavigationStack {
            List {
                if tab == 0 {
                    ForEach(groups, id: \.group) { section in
                        Section(section.group.title) {
                            ForEach(section.files) { file in
                                NavigationLink(value: file) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(NoteDisplay.title(file)).font(.body)
                                        let summary = NoteDisplay.summary(file)
                                        if !summary.isEmpty {
                                            Text(summary).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                                        }
                                    }
                                }
                            }
                        }
                    }
                } else {
                    let chats = app.store.conversations()
                    if chats.isEmpty {
                        Text("No chats yet.").foregroundStyle(.secondary)
                    }
                    ForEach(chats) { chat in
                        Button {
                            dismiss()
                            app.openConversation(chat.id)
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(chat.title).font(.headline)
                                    Spacer()
                                    Text(chat.updatedAt, format: .dateTime.month().day())
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Text(chat.preview).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                            }
                        }
                        .foregroundStyle(.primary)
                    }
                }
            }
            .navigationDestination(for: WorkspaceFile.self) { FileView(file: $0) }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Picker("View", selection: $tab) {
                        Text("Notes").tag(0)
                        Text("Chats").tag(1)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 220)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

extension NotebookView {
    /// About you first, then the path in lesson order, then the journal, newest first.
    fileprivate var groups: [(group: NoteDisplay.Group, files: [WorkspaceFile])] {
        let files = app.workspace.all().filter { NoteDisplay.isVisible($0.path) }
        return Dictionary(grouping: files) { NoteDisplay.group($0.path) }
            .sorted { $0.key < $1.key }
            .map { group, files in
                (group, group == .journal ? files.sorted { $0.path > $1.path } : files.sorted { $0.path < $1.path })
            }
    }
}

/// One note, opened from the list or from search.
struct FileView: View {
    let file: WorkspaceFile

    var body: some View {
        ReadableNote(file: file)
    }
}
