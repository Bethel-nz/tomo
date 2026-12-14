import SwiftUI

/// First launch: welcome, where the learner is starting (seeds the profile the agent reads),
/// then connect a model. Ends with the glow blooming open onto the lesson path.
struct OnboardingView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var step = 0
    @State private var level: StartingLevel?
    @State private var goals: Set<String> = []
    @State private var expanded: Provider? = .anthropic
    @State private var pickingModel: Provider?
    @State private var appeared = false
    @State private var blooming = false

    private static let goalOptions = [
        "Travel", "Anime & manga", "Games", "Work", "Friends & family", "Living in Japan", "Just curious",
    ]

    var body: some View {
        ZStack {
            background

            VStack(spacing: 0) {
                header
                    .frame(height: 52)
                    .padding(.horizontal, 16)
                ZStack {
                    switch step {
                    case 0: welcome.transition(page)
                    case 1: about.transition(page)
                    default: connect.transition(page)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                footer
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
            }
            .opacity(blooming ? 0 : 1)

            if blooming { Bloom() }
        }
        .sheet(item: $pickingModel) { provider in
            NavigationStack { ModelPickerView(provider: provider, dismissOnPick: true) }
        }
        .onAppear {
            withAnimation(reduceMotion ? .none : .spring(response: 0.9, dampingFraction: 0.82).delay(0.15)) {
                appeared = true
            }
        }
    }

    private var page: AnyTransition {
        reduceMotion ? .opacity : .asymmetric(
            insertion: .opacity.combined(with: .offset(x: 36)),
            removal: .opacity.combined(with: .offset(x: -36)))
    }

    private func go(_ next: Int) {
        withAnimation(.spring(response: 0.45, dampingFraction: 0.9)) { step = next }
    }

    private var background: some View {
        ZStack {
            Color.black
            RadialGradient(colors: [Color(red: 0.05, green: 0.22, blue: 0.24).opacity(0.6), .clear],
                           center: .topTrailing, startRadius: 0, endRadius: 460)
        }
        .ignoresSafeArea()
    }

    // MARK: Chrome

    private var header: some View {
        HStack {
            if step > 0 {
                Button { go(step - 1) } label: {
                    Image(systemName: "chevron.left")
                        .font(.body.weight(.semibold))
                        .frame(width: 40, height: 40)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel("Back")
            }
            Spacer()
            if step > 0 {
                HStack(spacing: 6) {
                    ForEach(1...2, id: \.self) { index in
                        Capsule()
                            .fill(index <= step ? Theme.accent : .white.opacity(0.18))
                            .frame(width: index == step ? 22 : 8, height: 6)
                    }
                }
                .accessibilityElement()
                .accessibilityLabel("Step \(step) of 2")
            }
            Spacer()
            if step > 0 { Color.clear.frame(width: 40, height: 40) }
        }
    }

    @ViewBuilder
    private var footer: some View {
        switch step {
        case 0:
            primary("Get started") { go(1) }
        case 1:
            primary("Continue", enabled: level != nil) { go(2) }
        default:
            VStack(spacing: 4) {
                primary("Start learning", enabled: app.hasKey(app.provider)) { finish() }
                if !app.hasKey(app.provider) {
                    Button("Skip for now") { finish() }
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 8)
                }
            }
        }
    }

    private func primary(_ title: String, enabled: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.body.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
        }
        .buttonStyle(.glassProminent)
        .tint(Theme.userBubble)
        .controlSize(.large)
        .disabled(!enabled)
    }

    private func title(_ text: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(text).font(.title.weight(.semibold))
            Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
        }
        .padding(.bottom, 8)
    }

    // MARK: Steps

    private var welcome: some View {
        VStack(spacing: 26) {
            Spacer()
            TomoMark(size: 132)
                .scaleEffect(appeared ? 1 : 0.55)
                .opacity(appeared ? 1 : 0)
            VStack(spacing: 8) {
                Text("Tomo").font(.system(size: 46, weight: .semibold, design: .rounded))
                Text("友 · friend").font(.title3).foregroundStyle(.secondary)
            }
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared ? 0 : 14)
            Text("A Japanese tutor that keeps notes on how you learn, and shapes every lesson around you.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 36)
                .opacity(appeared ? 1 : 0)
            Spacer()
            Spacer()
        }
    }

    private var about: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                title("Where are you starting?",
                      "Tomo uses this for your first lesson, then learns the rest by teaching you.")
                ForEach(StartingLevel.allCases) { option in
                    levelRow(option)
                }
                Text("What brings you to Japanese?")
                    .font(.headline)
                    .padding(.top, 18)
                FlowLayout(spacing: 8) {
                    ForEach(Self.goalOptions, id: \.self) { goal in
                        goalChip(goal)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .scrollIndicators(.hidden)
    }

    private func levelRow(_ option: StartingLevel) -> some View {
        let selected = level == option
        return Button {
            withAnimation(.snappy) { level = option }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(option.title).font(.body.weight(.semibold))
                    Text(option.detail).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(selected ? Theme.accent : .secondary)
            }
            .padding(16)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 20))
        .overlay {
            RoundedRectangle(cornerRadius: 20).strokeBorder(selected ? Theme.accent.opacity(0.7) : .clear, lineWidth: 1.5)
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func goalChip(_ goal: String) -> some View {
        let selected = goals.contains(goal)
        return Button {
            withAnimation(.snappy) {
                if selected { goals.remove(goal) } else { goals.insert(goal) }
            }
        } label: {
            Text(goal)
                .font(.subheadline.weight(selected ? .semibold : .regular))
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .glassEffect(selected ? .regular.tint(Theme.accent.opacity(0.35)).interactive() : .regular.interactive(),
                     in: .capsule)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var connect: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                title("Connect a model",
                      "Tomo runs on a model you choose, with your own API key. The key stays in this iPhone's Keychain. You can switch anytime in Settings.")
                ForEach(Provider.allCases) { provider in
                    ProviderCard(
                        provider: provider,
                        expanded: expanded == provider,
                        onTap: { withAnimation(.snappy) { expanded = expanded == provider ? nil : provider } },
                        onChooseModel: { pickingModel = provider })
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
    }

    private func finish() {
        app.saveStartingProfile(level: level, goals: goals.sorted())
        if reduceMotion {
            app.onboarded = true
            return
        }
        withAnimation(.easeOut(duration: 0.3)) { blooming = true }
        Task {
            try? await Task.sleep(for: .milliseconds(700))
            app.onboarded = true
        }
    }
}

/// The glow ring opening outward, the moment the lesson path takes over.
private struct Bloom: View {
    @State private var open = false

    var body: some View {
        ZStack {
            GlowRing()
                .frame(width: 140, height: 140)
                .scaleEffect(open ? 7 : 0.6)
                .opacity(open ? 0 : 1)
            TomoMark(size: 90)
                .scaleEffect(open ? 1.35 : 1)
                .opacity(open ? 0 : 1)
        }
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(.easeOut(duration: 0.9)) { open = true }
        }
    }
}
