import SwiftUI

/// Pieces shared by onboarding and Settings: provider cards, key entry, and the live model list.

struct ProviderBadge: View {
    let provider: Provider

    var body: some View {
        Image(systemName: provider.symbol)
            .font(.system(size: 17, weight: .medium))
            .frame(width: 40, height: 40)
            .glassEffect(.regular, in: .circle)
            .accessibilityHidden(true)
    }
}

struct ProviderCard: View {
    @Environment(AppModel.self) private var app
    let provider: Provider
    let expanded: Bool
    let onTap: () -> Void
    let onChooseModel: () -> Void

    private var connected: Bool { app.hasKey(provider) }
    private var active: Bool { connected && app.provider == provider }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button(action: onTap) {
                HStack(spacing: 14) {
                    ProviderBadge(provider: provider)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(provider.name).font(.body.weight(.semibold))
                        Text(active ? "Connected · in use" : connected ? "Connected" : provider.blurb)
                            .font(.subheadline)
                            .foregroundStyle(connected ? Theme.accent : .secondary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(expanded ? 180 : 0))
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)

            if expanded {
                if connected {
                    Button(action: onChooseModel) {
                        HStack {
                            Text("Model").foregroundStyle(.secondary)
                            Spacer()
                            Text(app.modelName(provider) ?? "Choose").lineLimit(1)
                            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        }
                        .font(.subheadline)
                        .padding(.horizontal, 14)
                        .frame(height: 46)
                        .background(.white.opacity(0.06), in: .rect(cornerRadius: 14))
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
                KeyEntry(provider: provider)
                    .transition(.opacity)
            }
        }
        .padding(16)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
        .overlay {
            RoundedRectangle(cornerRadius: 24)
                .strokeBorder(active ? Theme.accent.opacity(0.6) : .clear, lineWidth: 1.5)
        }
    }
}

/// Paste a key, then Connect: fetching the model list is the key check.
struct KeyEntry: View {
    @Environment(AppModel.self) private var app
    let provider: Provider

    @State private var key = ""
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                SecureField(app.hasKey(provider) ? "Paste a new key to replace it" : provider.keyPlaceholder, text: $key)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .textContentType(.password)
                    .submitLabel(.go)
                    .onSubmit(connect)
                Button {
                    key = UIPasteboard.general.string ?? key
                } label: {
                    Image(systemName: "doc.on.clipboard").frame(width: 32, height: 32).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Paste key")
            }
            .padding(.horizontal, 14)
            .frame(height: 46)
            .background(.white.opacity(0.06), in: .rect(cornerRadius: 14))

            if let error {
                Text(error).font(.footnote).foregroundStyle(.orange)
            }

            HStack {
                Link(destination: provider.keyPage) {
                    Label("Get a key", systemImage: "arrow.up.right").font(.footnote)
                }
                Spacer()
                Button(action: connect) {
                    Group {
                        if busy {
                            ProgressView().controlSize(.small)
                        } else {
                            Text(app.hasKey(provider) ? "Replace" : "Connect").font(.subheadline.weight(.semibold))
                        }
                    }
                    .frame(minWidth: 72)
                }
                .buttonStyle(.glassProminent)
                .tint(Theme.userBubble)
                .disabled(key.isBlank || busy)
            }
        }
    }

    private func connect() {
        guard !key.isBlank, !busy else { return }
        busy = true
        error = nil
        Task {
            do {
                try await app.connect(provider, key: key)
                key = ""
            } catch let failure as ProviderError where failure.code == "authentication_error" {
                self.error = "That key didn't work. Check it and try again."
            } catch {
                self.error = error.localizedDescription
            }
            busy = false
        }
    }
}

/// The provider's live model list: searchable, refreshable, recommended model first.
struct ModelPickerView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let provider: Provider
    var dismissOnPick = false

    @State private var query = ""
    @State private var loading = false
    @State private var error: String?

    private var models: [ModelInfo] {
        let recommended = ModelCatalog.recommended(provider, in: app.catalog(provider))
        let all = app.catalog(provider).sorted { a, _ in a.id == recommended }
        guard !query.isBlank else { return all }
        return all.filter { $0.id.localizedCaseInsensitiveContains(query) || $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        List {
            if let error {
                Text(error).font(.subheadline).foregroundStyle(.orange)
            }
            if models.isEmpty && !loading {
                Text(app.hasKey(provider) ? "No models found." : "Connect \(provider.name) first.")
                    .foregroundStyle(.secondary)
            }
            ForEach(models) { model in
                Button {
                    app.select(model.id, for: provider)
                    if dismissOnPick { dismiss() }
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(model.name)
                                if model.id == ModelCatalog.recommended(provider, in: app.catalog(provider)) {
                                    Text("Recommended")
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(Theme.accent.opacity(0.18), in: .capsule)
                                        .foregroundStyle(Theme.accent)
                                }
                            }
                            if model.name != model.id {
                                Text(model.id).font(.caption.monospaced()).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        if app.provider == provider && app.selectedModel(provider) == model.id {
                            Image(systemName: "checkmark").foregroundStyle(Theme.accent)
                        }
                    }
                    .contentShape(.rect)
                }
                .foregroundStyle(.primary)
            }
        }
        .overlay { if loading && models.isEmpty { ProgressView() } }
        .searchable(text: $query, prompt: "Search \(provider.name) models")
        .refreshable { await refresh() }
        .navigationTitle("\(provider.name) models")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { Task { await refresh() } } label: { Image(systemName: "arrow.clockwise") }
                    .disabled(loading || !app.hasKey(provider))
                    .accessibilityLabel("Refresh models")
            }
        }
        .task { if app.catalog(provider).isEmpty { await refresh() } }
    }

    private func refresh() async {
        loading = true
        error = nil
        do {
            try await app.refreshModels(provider)
        } catch {
            self.error = error.localizedDescription
        }
        loading = false
    }
}

/// Wraps children onto new lines, like text.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width {
                x = 0
                y += row + spacing
                row = 0
            }
            x += size.width + spacing
            row = max(row, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: proposal.width ?? widest, height: y + row)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, row: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += row + spacing
                row = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            row = max(row, size.height)
        }
    }
}
