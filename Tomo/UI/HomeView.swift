import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var app
    @State private var searching = false
    @State private var showSettings = false
    @State private var showNotebook = false
    @State private var openFile: WorkspaceFile?
    @Namespace private var glass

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
                        LessonPath(lessons: app.lessons) { app.open($0) }
                            .padding(.top, 22)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 72)
                    .padding(.bottom, 120)
                }
                .scrollIndicators(.hidden)
                .blur(radius: searching ? 18 : 0)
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
            .sheet(item: $openFile) { file in
                NavigationStack { FileView(file: file) }
            }
            .onAppear { app.reloadLessons() }
        }
    }

    private var background: some View {
        ZStack {
            Color.black
            RadialGradient(colors: [Color(red: 0.05, green: 0.22, blue: 0.24).opacity(0.55), .clear],
                           center: .topTrailing, startRadius: 0, endRadius: 420)
        }
        .ignoresSafeArea()
    }

    // MARK: Top bar + glass search

    private var topBar: some View {
        GlassEffectContainer(spacing: 12) {
            if searching {
                SearchPanel(
                    onClose: { setSearching(false) },
                    onOpenFile: { file in openFile = file },
                    onOpenChat: { id in
                        setSearching(false)
                        app.openConversation(id)
                    })
                .glassEffect(.regular, in: .rect(cornerRadius: 28))
                .glassEffectID("search", in: glass)
            } else {
                HStack(spacing: 10) {
                    Button { setSearching(true) } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                            Text("Search notes and chats")
                            Spacer(minLength: 0)
                        }
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 16)
                        .frame(height: 44)
                        .contentShape(.capsule)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .capsule)
                    .glassEffectID("search", in: glass)

                    Button { showSettings = true } label: {
                        Image(systemName: "gearshape")
                            .font(.body.weight(.medium))
                            .frame(width: 44, height: 44)
                            .contentShape(.circle)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .circle)
                    .glassEffectID("settings", in: glass)
                    .accessibilityLabel("Settings")
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
    }

    private func setSearching(_ on: Bool) {
        withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { searching = on }
    }

    // MARK: Course header

    private var languagePill: some View {
        Menu {
            Button {} label: { Label("Japanese", systemImage: "checkmark") }
            Button("Korean (soon)") {}.disabled(true)
            Button("Spanish (soon)") {}.disabled(true)
        } label: {
            HStack(spacing: 6) {
                Text("🇯🇵")
                Text("Japanese").font(.headline)
                Image(systemName: "chevron.down").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            .foregroundStyle(.primary)
            .padding(.vertical, 6)
        }
        .tint(.primary)
    }

    private var doneCount: Int { app.lessons.filter { $0.status == .done }.count }

    private var courseCard: some View {
        HStack(spacing: 14) {
            ZStack {
                LinearGradient(colors: [Color(red: 0.11, green: 0.22, blue: 0.36), Color(red: 0.95, green: 0.82, blue: 0.68)],
                               startPoint: .top, endPoint: .bottom)
                Text("あ").font(.system(size: 30, weight: .medium, design: .rounded)).foregroundStyle(.white)
            }
            .frame(width: 60, height: 60)
            .clipShape(.rect(cornerRadius: 14))

            VStack(alignment: .leading, spacing: 3) {
                Text("Read Hiragana").font(.headline)
                Text("\(doneCount) of \(app.lessons.count) lessons")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .contentTransition(.numericText())
            }
            Spacer()
        }
        .padding(12)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
    }

    private var chapterCard: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                Text("1. Meet the kana").font(.headline)
                Text("Tomo adapts this path as you go")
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
            Label("Talk freely", systemImage: "bubble.left.and.bubble.right")
                .font(.body.weight(.medium))
                .padding(.horizontal, 8)
        }
        .buttonStyle(.glass)
        .controlSize(.large)
        .padding(.bottom, 8)
    }
}

// MARK: - Lesson path

struct LessonPath: View {
    let lessons: [Lesson]
    let onOpen: (Lesson) -> Void

    private static let offsets: [CGFloat] = [8, 32, 56, 32]

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            ForEach(Array(lessons.enumerated()), id: \.element.id) { index, lesson in
                Button { onOpen(lesson) } label: { node(lesson) }
                    .buttonStyle(.plain)
                    .disabled(lesson.status == .locked)
                    .padding(.leading, Self.offsets[index % Self.offsets.count])
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func node(_ lesson: Lesson) -> some View {
        HStack(spacing: 18) {
            ZStack {
                if lesson.status == .current {
                    GlowRing().frame(width: 74, height: 74)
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
