import SwiftUI

/// The listed languages as chips, plus a field for any other. Used in setup and in the switch sheet.
struct LanguagePicker: View {
    @Binding var selection: Language?
    @State private var custom = ""

    private var customSelected: Bool {
        selection.map { !Language.common.contains($0) } ?? false
    }

    var body: some View {
        VStack(spacing: 22) {
            FlowLayout(spacing: 8) {
                ForEach(Language.common) { option in
                    chip(option)
                }
            }
            otherField
        }
        .onAppear {
            if let selection, !Language.common.contains(selection) { custom = selection.name }
        }
        .sensoryFeedback(.selection, trigger: selection)
    }

    private func chip(_ option: Language) -> some View {
        let selected = selection == option
        return Button {
            selection = option
        } label: {
            HStack(spacing: 6) {
                Text(option.name).font(.subheadline.weight(.semibold))
                if option.native != option.name {
                    Text(option.native).font(.subheadline).foregroundStyle(selected ? Theme.accent.opacity(0.8) : .secondary)
                }
            }
            .foregroundStyle(selected ? Theme.accent : .primary)
            .padding(.horizontal, 14)
            .frame(height: 42)
            .background(selected ? Theme.accent.opacity(0.14) : Theme.surface, in: .capsule)
            .overlay { Capsule().strokeBorder(selected ? Theme.accent : .clear, lineWidth: 1.5) }
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(option.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var otherField: some View {
        TextField("Another language", text: $custom)
            .submitLabel(.done)
            .autocorrectionDisabled()
            .padding(.horizontal, 18)
            .frame(height: 48)
            .background(customSelected ? Theme.accent.opacity(0.14) : Theme.surface, in: .capsule)
            .overlay { Capsule().strokeBorder(customSelected ? Theme.accent : .clear, lineWidth: 1.5) }
            .onChange(of: custom) {
                let typed = custom.trimmingCharacters(in: .whitespacesAndNewlines)
                if !typed.isEmpty {
                    selection = .named(typed)
                } else if customSelected {
                    selection = nil
                }
            }
    }
}

/// Switching language from the home screen: one choice, so a sheet rather than all of setup.
struct LanguageSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var choice: Language?

    private var isNew: Bool { choice != nil && choice != app.language }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Switch language")
                    .font(.title2.weight(.semibold))
                Text(isNew
                     ? "Tomo starts a fresh path for \(choice!.name). Your \(app.language?.name ?? "current") lessons and cards stay, and come back if you switch again."
                     : "Pick the language you want to learn next.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
                    .animation(.easeOut(duration: 0.2), value: isNew)
            }
            .padding(.top, 28)
            .padding(.bottom, 20)

            ScrollView {
                LanguagePicker(selection: $choice)
                    .padding(.bottom, 12)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)

            Button(isNew ? "Learn \(choice!.name)" : "Keep \(app.language?.name ?? "this one")") {
                if isNew, let choice { app.switchLanguage(to: choice) }
                dismiss()
            }
            .buttonStyle(.pill)
            .contentTransition(.identity)
            .padding(.vertical, 12)
        }
        .padding(.horizontal, 20)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onAppear { choice = app.language }
    }
}
