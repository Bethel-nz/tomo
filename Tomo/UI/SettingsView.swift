import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var expanded: Provider?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    section("Model")
                    NavigationLink {
                        ModelPickerView(provider: app.provider)
                    } label: {
                        HStack(spacing: 14) {
                            ProviderBadge(provider: app.provider)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(app.modelName(app.provider) ?? "Choose a model").font(.body.weight(.semibold))
                                Text(app.hasKey(app.provider) ? "via \(app.provider.name)" : "\(app.provider.name) isn't connected")
                                    .font(.subheadline)
                                    .foregroundStyle(app.hasKey(app.provider) ? Color.secondary : Color.orange)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                        }
                        .padding(16)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 24))

                    section("Providers")
                    ForEach(Provider.allCases) { provider in
                        ProviderCard(
                            provider: provider,
                            expanded: expanded == provider,
                            onTap: { withAnimation(.snappy) { expanded = expanded == provider ? nil : provider } },
                            onChooseModel: { app.provider = provider })
                        if expanded == provider && app.hasKey(provider) {
                            Button("Remove \(provider.name) key", role: .destructive) { app.removeKey(provider) }
                                .font(.subheadline)
                                .padding(.leading, 16)
                        }
                    }
                    Text("Keys stay in this iPhone's Keychain, never in Tomo's database. Connecting fetches the provider's current model list.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)

                    section("How Tomo remembers")
                    Text("Tomo keeps its own notes as files: a profile of you, your weak spots, and the lesson path. It reads them at the start of every chat and rewrites them as it learns. Notes and chats stay on this device.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(16)
                        .glassEffect(.regular, in: .rect(cornerRadius: 24))

                    Button("Replay setup") {
                        dismiss()
                        app.onboarded = false
                    }
                    .font(.subheadline)
                    .padding(.top, 8)
                    .padding(.leading, 4)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 32)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func section(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.top, 14)
            .padding(.leading, 4)
    }
}
