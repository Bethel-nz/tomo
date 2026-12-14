import SwiftUI

/// Tomo's notes (the agent's files) and past chats.
struct NotebookView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var tab = 0

    var body: some View {
        NavigationStack {
            List {
                if tab == 0 {
                    Section {
                        ForEach(app.workspace.all()) { file in
                            NavigationLink(value: file) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(file.path).font(.callout.monospaced())
                                    Text("Updated \(file.updatedAt, style: .relative) ago")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    } footer: {
                        Text("Tomo writes these itself and reads them at the start of every chat.")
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

struct FileView: View {
    let file: WorkspaceFile

    var body: some View {
        ScrollView {
            Text(file.content)
                .font(.callout.monospaced())
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
        }
        .navigationTitle(file.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}
