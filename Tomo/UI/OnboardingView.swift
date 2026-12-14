import SwiftUI

/// First launch: a short intro, then one question per screen (language, level, time a day),
/// a look at how Tomo coaches, and connecting a model. Finishing slides it away like a sheet (see RootView).
struct OnboardingView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    enum Step: Int, CaseIterable {
        case intro, language, level, time, coach, connect
    }

    @State private var step: Step = .intro
    @State private var forward = true
    @State private var language: Language?
    @State private var assessment = SelfAssessment.start
    @State private var minutes = 15
    @State private var expanded: Provider? = .anthropic
    @State private var pickingModel: Provider?

    var body: some View {
        ZStack {
            Backdrop()

            Group {
                if step == .intro {
                    IntroCarousel { go(.language) }
                        .transition(.opacity)
                } else {
                    setup
                        .transition(.opacity)
                }
            }
        }
        .sheet(item: $pickingModel) { provider in
            NavigationStack { ModelPickerView(provider: provider, dismissOnPick: true) }
        }
        .onAppear {
            // Replaying setup starts from what the learner chose last time.
            language = app.language
            minutes = app.dailyMinutes
        }
    }

    private func go(_ next: Step) {
        forward = next.rawValue > step.rawValue
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.5, dampingFraction: 0.88)) {
            step = next
        }
    }

    private var page: AnyTransition {
        let shift: CGFloat = forward ? 40 : -40
        return reduceMotion ? .opacity : .asymmetric(
            insertion: .opacity.combined(with: .offset(x: shift)),
            removal: .opacity.combined(with: .offset(x: -shift)))
    }

    // MARK: Setup chrome

    private var setup: some View {
        VStack(spacing: 0) {
            progress
                .frame(height: 44)
            ZStack {
                content
                    .id(step)
                    .transition(page)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            bottomBar
                .padding(.top, 12)
                .padding(.bottom, 8)
        }
        .padding(.horizontal, 20)
    }

    private var progress: some View {
        let steps = Step.allCases.dropFirst()
        return HStack(spacing: 6) {
            ForEach(steps, id: \.self) { item in
                Capsule()
                    .fill(item.rawValue <= step.rawValue ? Theme.accent : Color.white.opacity(0.16))
                    .frame(width: item == step ? 24 : 8, height: 6)
            }
        }
        .animation(.snappy, value: step)
        .accessibilityElement()
        .accessibilityLabel("Step \(step.rawValue) of \(steps.count)")
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case .intro: EmptyView()
        case .language: languageStep
        case .level: levelStep
        case .time: timeStep
        case .coach: coachStep
        case .connect: connectStep
        }
    }

    private var bottomBar: some View {
        VStack(spacing: 4) {
            HStack(spacing: 12) {
                Button { go(Step(rawValue: step.rawValue - 1) ?? .intro) } label: {
                    Image(systemName: "chevron.left")
                        .font(.body.weight(.semibold))
                        .frame(width: 54, height: 54)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel("Back")

                Button(nextTitle) { next() }
                    .buttonStyle(.pill)
                    .contentTransition(.identity)
                    .disabled(!canContinue)
            }
            if step == .connect && !app.hasKey(app.provider) {
                Button("Skip for now") { finish() }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            }
        }
    }

    private var nextTitle: String {
        switch step {
        case .level: "This is me right now"
        case .coach: "Continue"
        case .connect: "Start learning"
        default: "Next"
        }
    }

    private var canContinue: Bool {
        switch step {
        case .language: language != nil
        case .connect: app.hasKey(app.provider)
        default: true
        }
    }

    private func next() {
        switch step {
        case .connect: finish()
        default: go(Step(rawValue: step.rawValue + 1) ?? .connect)
        }
    }

    // MARK: Steps

    private var languageStep: some View {
        ScrollView {
            VStack(spacing: 22) {
                QuestionHeader("Which language are you learning?",
                               "Tomo builds your first lessons around it. You can switch later from the home screen.")
                VStack(spacing: 4) {
                    Text(language?.native ?? "—")
                        .font(.system(size: 44, weight: .semibold, design: .rounded))
                        .foregroundStyle(language == nil ? Color.white.opacity(0.25) : Color.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .contentTransition(.opacity)
                    Text(language?.name ?? "Pick one below")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .animation(.snappy, value: language)
                .frame(height: 84)

                LanguagePicker(selection: $language)
            }
            .padding(.top, 8)
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .sensoryFeedback(.selection, trigger: language)
    }

    private var levelStep: some View {
        VStack(spacing: 18) {
            QuestionHeader("Where are you with \(language?.name ?? "it") right now?",
                           "Move the light: further right if you understand more, higher if you can say more.")
            VStack(spacing: 4) {
                Text(assessment.level.title)
                    .font(.system(size: 34, weight: .semibold, design: .rounded))
                    .contentTransition(.opacity)
                Text(assessment.level.detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .contentTransition(.opacity)
            }
            .animation(.snappy, value: assessment.level)
            LevelField(assessment: $assessment)
                .aspectRatio(1, contentMode: .fit)
                .frame(maxHeight: .infinity)
        }
        .padding(.top, 8)
        .sensoryFeedback(.selection, trigger: assessment.level)
    }

    private var timeStep: some View {
        VStack(spacing: 0) {
            QuestionHeader("How much time can you give it a day?",
                           "Short and daily beats long and rare. Tomo sizes each lesson to fit.")
            Spacer(minLength: 24)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(minutes)")
                    .font(.system(size: 104, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(minutes)))
                Text("min").font(.title2.weight(.medium)).foregroundStyle(.secondary)
            }
            .animation(.snappy, value: minutes)
            Text(Self.hint(for: minutes))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(.bottom, 28)
                .contentTransition(.opacity)
                .animation(.easeOut(duration: 0.2), value: Self.hint(for: minutes))
            MinuteTicks(minutes: $minutes)
                .padding(.horizontal, -20)
            Spacer(minLength: 24)
            Spacer(minLength: 0)
        }
        .padding(.top, 8)
    }

    static func hint(for minutes: Int) -> String {
        switch minutes {
        case ..<10: "A quick daily habit"
        case ..<20: "One short lesson a day"
        case ..<35: "A lesson and some free talk"
        default: "Deep practice, every day"
        }
    }

    private var coachStep: some View {
        VStack(spacing: 0) {
            QuestionHeader("Meet Tomo, your tutor",
                           "You talk, Tomo remembers, and every lesson builds on the last.")
            PhoneFrame {
                ChatPreview(language: language ?? .named("Spanish"))
            }
            .frame(width: 236)
            .frame(maxHeight: .infinity, alignment: .top)
            .padding(.top, 12)
            CoachTips(minutes: minutes)
                .frame(height: 104)
        }
        .padding(.top, 8)
    }

    private var connectStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                QuestionHeader("Connect a model",
                               "Tomo runs on a model you choose, with your own API key. The key stays in this iPhone's Keychain.")
                    .padding(.bottom, 8)
                ForEach(Provider.allCases) { provider in
                    ProviderCard(
                        provider: provider,
                        expanded: expanded == provider,
                        onTap: { withAnimation(.snappy) { expanded = expanded == provider ? nil : provider } },
                        onChooseModel: { pickingModel = provider })
                }
            }
            .padding(.top, 8)
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
    }

    private func finish() {
        guard let language else {
            go(.language)
            return
        }
        app.startCourse(language: language, assessment: assessment, minutes: minutes)
        app.onboarded = true
    }
}

/// The big question at the top of each setup screen, on a rounded panel.
struct QuestionHeader: View {
    let question: String
    let note: String

    init(_ question: String, _ note: String) {
        self.question = question
        self.note = note
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(question)
                .font(.system(size: 30, weight: .semibold))
                .tracking(-0.5)
                .lineSpacing(-2)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(note)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }
}
