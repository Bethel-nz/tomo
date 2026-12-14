import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var app
    @State private var searching = false
    @State private var showSettings = false
    @State private var showNotebook = false
    @State private var showDeck = false
    @State private var switchingLanguage = false
    /// False for the moment setup hands over, so the path can arrive.
    @State private var arrived = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var openFile: WorkspaceFile?
    @Namespace private var glass
    /// How far the home screen is pulled down past its top, in points.
    @State private var pull: CGFloat = 0
    @State private var dragging = false
    /// Pulling this far and letting go opens search.
    private let pullToSearch: CGFloat = 70
    private var pullArmed: Bool { pull >= pullToSearch }

    var body: some View {
        @Bindable var app = app
        NavigationStack(path: $app.path) {
            ZStack(alignment: .top) {
                background

                ScrollView {
                    VStack(spacing: 14) {
                        languagePill
                        courseCard
                        chapterCard
                        LessonPath(lessons: app.lessons, arrived: arrived) { app.open($0) }
                            .padding(.top, 22)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 72)
                    .padding(.bottom, 120)
                }
                .scrollIndicators(.hidden)
                // Pulling down at the top grows the search pill; letting go past the mark opens it.
                .onScrollGeometryChange(for: CGFloat.self) { geo in
                    max(0, -(geo.contentOffset.y + geo.contentInsets.top))
                } action: { _, overscroll in
                    pull = overscroll
                }
                .onScrollPhaseChange { old, new in
                    dragging = new == .interacting
                    if old == .interacting, new != .interacting, pullArmed, !searching {
                        setSearching(true)
                    }
                }
                .sensoryFeedback(.impact(weight: .light), trigger: pullArmed) { _, armed in armed && dragging }
                .blur(radius: searching ? 18 : pullProgress * 10)
                .overlay {
                    if searching {
                        Color.black.opacity(0.45)
                            .ignoresSafeArea()
                            .onTapGesture { setSearching(false) }
                            .transition(.opacity)
                    }
                }
                .safeAreaInset(edge: .bottom) {
                    if !searching { freeTalkButton }
                }

                topBar
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .chat(let id): ChatView(conversationId: id).id(id)
                }
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .sheet(isPresented: $showNotebook) { NotebookView() }
            .fullScreenCover(isPresented: $showDeck) { DeckView() }
            .sheet(isPresented: $switchingLanguage) { LanguageSheet() }
            .sheet(item: $openFile) { file in
                NavigationStack { FileView(file: file) }
            }
            .onAppear { app.reloadLessons() }
            .onChange(of: app.onboarded) {
                guard app.onboarded, !reduceMotion else { return }
                var reset = Transaction()
                reset.disablesAnimations = true
                withTransaction(reset) { arrived = false }
                // Once setup is mostly out of the way.
                withAnimation(.spring(response: 0.6, dampingFraction: 1).delay(0.25)) { arrived = true }
            }
        }
    }

    private var background: some View {
        Backdrop()
    }

    // MARK: Top bar + glass search

    private var topBar: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(alignment: .top, spacing: 10 * (1 - settingsFold)) {
                // One card from pill to open panel: pulling grows it over the panel inside,
                // letting go past the mark (or a tap) unclips the rest.
                SearchPanel(
                    active: searching,
                    reveal: 44 + pullStretch,
                    cornerRadius: searchRadius,
                    onOpen: { setSearching(true) },
                    onClose: { setSearching(false) },
                    onOpenFile: { file in openFile = file },
                    onOpenChat: { id in
                        setSearching(false)
                        app.openConversation(id)
                    })
                .glassEffect(.regular.interactive(!searching), in: .rect(cornerRadius: searchRadius))
                .glassEffectID("search", in: glass)

                Button { showSettings = true } label: {
                    Image(systemName: "gearshape")
                        .font(.body.weight(.medium))
                        .opacity(1 - settingsFold)
                        .scaleEffect(1 - settingsFold * 0.5)
                        // Shrinks into the growing card so the card can take the full width.
                        .frame(width: 44 * (1 - settingsFold), height: 44 * (1 - settingsFold))
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .glassEffectID("settings", in: glass)
                .frame(height: 44)
                .accessibilityLabel("Settings")
                .accessibilityHidden(settingsFold == 1)
                .allowsHitTesting(settingsFold < 0.5)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
    }

    /// 0 at rest, 1 once the pull has reached the point where letting go opens search.
    private var pullProgress: CGFloat {
        searching ? 0 : min(pull / pullToSearch, 1)
    }

    /// Extra height the search pill takes on while the screen is pulled down. It follows the
    /// finger up to the mark, then gives a little more.
    private var pullStretch: CGFloat {
        guard !searching else { return 0 }
        let p = min(pull, pullToSearch)
        let past = max(0, pull - pullToSearch)
        return p * 1.4 + past * 0.3
    }

    /// From the pill's round ends to the open card's corners.
    private var searchRadius: CGFloat { searching ? 28 : 22 + 6 * pullProgress }

    /// How far the settings button has faded into the search card: with the pull, and fully while open.
    private var settingsFold: CGFloat { searching ? 1 : pullProgress }

    private func setSearching(_ on: Bool) {
        withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { searching = on }
    }

    // MARK: Course header

    private var languageName: String { app.language?.name ?? "a language" }

    private var languagePill: some View {
        Button { switchingLanguage = true } label: {
            HStack(spacing: 6) {
                Text("Learning").foregroundStyle(.secondary)
                Text(languageName).font(.headline)
                Image(systemName: "chevron.down").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            .padding(.vertical, 6)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Learning \(languageName)")
        .accessibilityHint("Switch language")
    }

    private var doneCount: Int { app.lessons.filter { $0.status == .done }.count }

    private var courseCard: some View {
        HStack(spacing: 14) {
            Text(app.language?.glyph ?? "?")
                .font(.system(size: 28, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.accent)
                .minimumScaleFactor(0.6)
                .frame(width: 60, height: 60)
                .background(Theme.accent.opacity(0.12), in: .rect(cornerRadius: 14))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(app.language?.native ?? "Your course").font(.headline)
                Text("\(doneCount) of \(app.lessons.count) lessons · \(app.dailyMinutes) min a day")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .contentTransition(.numericText())
            }
            Spacer()
            Button { showDeck = true } label: {
                VStack(spacing: 0) {
                    Text("\(app.deck.count)")
                        .font(.title3.weight(.semibold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Text(app.deck.count == 1 ? "card" : "cards")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(width: 64, height: 56)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Your cards, \(app.deck.count)")
        }
        .padding(12)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
    }

    private var chapterCard: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Your path").font(.headline)
                Text("Tomo reshapes it as you learn")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            Rectangle().fill(.white.opacity(0.12)).frame(width: 1, height: 36)
            Button { showNotebook = true } label: {
                Image(systemName: "book.closed")
                    .font(.title3)
                    .frame(width: 56, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Tomo's notes and past chats")
        }
        .padding(.leading, 18)
        .padding(.vertical, 14)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
    }

    private var freeTalkButton: some View {
        Button { app.openFreeTalk() } label: {
            Text("Talk freely")
                .font(.body.weight(.medium))
                .padding(.horizontal, 12)
        }
        .buttonStyle(.glass)
        .controlSize(.large)
        .padding(.bottom, 8)
    }
}

// MARK: - Lesson path

struct LessonPath: View {
    let lessons: [Lesson]
    var arrived = true
    let onOpen: (Lesson) -> Void

    private static let offsets: [CGFloat] = [8, 32, 56, 32]

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            ForEach(Array(lessons.enumerated()), id: \.element.id) { index, lesson in
                Button { onOpen(lesson) } label: { node(lesson) }
                    .buttonStyle(.plain)
                    .disabled(lesson.status == .locked)
                    .padding(.leading, Self.offsets[index % Self.offsets.count])
                    // Rows rise in order, a beat apart; the current ring then closes (see `node`).
                    .opacity(arrived ? 1 : 0)
                    .offset(y: arrived ? 0 : 18)
                    .animation(arrived ? .spring(response: 0.6, dampingFraction: 1).delay(0.25 + Double(min(index, 6)) * 0.05) : nil,
                               value: arrived)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func node(_ lesson: Lesson) -> some View {
        HStack(spacing: 18) {
            ZStack {
                if lesson.status == .current {
                    GlowRing(progress: arrived ? 1 : 0)
                        .frame(width: 74, height: 74)
                        .animation(arrived ? .easeInOut(duration: 0.8).delay(0.55) : nil, value: arrived)
                }
                Circle()
                    .fill(Color.white.opacity(0.001))
                    .frame(width: 60, height: 60)
                    .glassEffect(.regular.interactive(), in: .circle)
                icon(lesson.status)
            }
            .frame(width: 74, height: 74)

            VStack(alignment: .leading, spacing: 3) {
                Text(lesson.title)
                    .font(lesson.status == .current ? .body.weight(.semibold) : .body)
                    .foregroundStyle(lesson.status == .locked ? .secondary : .primary)
                if lesson.status == .current {
                    Text("Up next").font(.caption).foregroundStyle(.secondary)
                } else if lesson.status == .done {
                    Text("Done · review anytime").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityHint(lesson.status == .locked ? "Locked" : "Opens the lesson chat")
    }

    @ViewBuilder
    private func icon(_ status: Lesson.Status) -> some View {
        switch status {
        case .current:
            Image(systemName: "bubble.left.fill").font(.title3).foregroundStyle(Theme.accent)
        case .done:
            Image(systemName: "checkmark").font(.headline).foregroundStyle(.white)
        case .locked:
            Image(systemName: "lock.fill").font(.subheadline).foregroundStyle(.secondary)
        }
    }
}
