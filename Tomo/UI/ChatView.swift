import SwiftUI

struct ShareItem: Identifiable {
    let id = UUID()
    let text: String
}

struct ChatView: View {
    @Environment(AppModel.self) private var app
    let conversationId: Int64

    @State private var session: ChatSession?
    @State private var draft = ""
    @State private var share: ShareItem?
    @State private var showSettings = false
    @FocusState private var inputFocused: Bool

    var body: some View {
        Group {
            if let session {
                chat(session)
            } else {
                Color.black.ignoresSafeArea()
            }
        }
        .onAppear {
            if session == nil { session = ChatSession(app: app, conversationId: conversationId) }
        }
        .sheet(item: $share) { ShareCardSheet(text: $0.text, language: app.language?.name) }
        .sheet(isPresented: $showSettings) { SettingsView() }
    }

    private func chat(_ session: ChatSession) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if session.items.isEmpty && !session.isWorking {
                        EmptyChat(title: session.title, isLesson: session.lessonPath != nil,
                                  language: app.language?.name) { prompt in
                            session.send(prompt)
                        }
                    }
                    ForEach(session.items) { item in
                        MessageRow(item: item) { share = ShareItem(text: item.text) }
                    }
                    if !session.streamingText.isEmpty {
                        MessageRow(item: ChatItem(id: -1, role: "assistant", text: session.streamingText, actions: []))
                    }
                    if let activity = session.activity {
                        ThinkingPill(text: activity)
                    }
                    if let error = session.error {
                        ErrorNote(message: error, showSettings: app.makeClient() == nil) { showSettings = true }
                    }
                    Color.clear.frame(height: 1).id("end")
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
            }
            .defaultScrollAnchor(.bottom)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: session.items.count) {
                withAnimation(.smooth) { proxy.scrollTo("end", anchor: .bottom) }
            }
            .onChange(of: session.streamingText) {
                proxy.scrollTo("end", anchor: .bottom)
            }
        }
        .background(Color.black.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) { inputBar(session) }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                HStack(spacing: 8) {
                    TomoMark(size: 22)
                    Text(session.title).font(.headline).lineLimit(1)
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { app.startOver(from: conversationId) } label: {
                        Label("New chat", systemImage: "square.and.pencil")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                }
                .accessibilityLabel("More")
            }
        }
    }

    private func inputBar(_ session: ChatSession) -> some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField("Message Tomo", text: $draft, axis: .vertical)
                .lineLimit(1...5)
                .focused($inputFocused)
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .glassEffect(.regular, in: .rect(cornerRadius: 23))

            Button {
                if session.isWorking {
                    session.stop()
                } else {
                    session.send(draft)
                    if session.isWorking { draft = "" }
                }
            } label: {
                Image(systemName: session.isWorking ? "stop.fill" : "arrow.up")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.onAccent)
                    .frame(width: 46, height: 46)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.tint(Theme.accent).interactive(), in: .circle)
            .disabled(!session.isWorking && draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityLabel(session.isWorking ? "Stop" : "Send")
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
    }
}

// MARK: - Rows

struct MessageRow: View {
    let item: ChatItem
    var onShare: (() -> Void)?

    var body: some View {
        if item.role == "user" {
            HStack {
                Spacer(minLength: 56)
                Text(item.text)
                    .padding(.horizontal, 15)
                    .padding(.vertical, 10)
                    .foregroundStyle(Theme.onAccent)
                    .background(Theme.accent, in: .rect(cornerRadius: 20))
                    .contextMenu {
                        Button { UIPasteboard.general.string = item.text } label: { Label("Copy", systemImage: "doc.on.doc") }
                    }
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                if !item.text.isEmpty {
                    Text(item.text.markdown)
                        .padding(.horizontal, 15)
                        .padding(.vertical, 11)
                        .background(Theme.assistantBubble, in: .rect(cornerRadius: 20))
                        .contextMenu {
                            Button { UIPasteboard.general.string = item.text } label: { Label("Copy", systemImage: "doc.on.doc") }
                            if let onShare {
                                Button(action: onShare) { Label("Share as image", systemImage: "photo") }
                            }
                        }
                }
                ForEach(item.cards) { card in
                    VStack(alignment: .leading, spacing: 6) {
                        FlashcardView(card: card)
                            .frame(width: 250, height: 156)
                        Text("Added to your cards")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.leading, 6)
                    }
                    .padding(.top, 4)
                }
                if !item.actions.isEmpty {
                    Text(item.actions.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.leading, 6)
                }
            }
            .padding(.trailing, 40)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct ThinkingPill: View {
    let text: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    var body: some View {
        HStack(spacing: 8) {
            TomoMark(size: 18)
                .scaleEffect(pulse ? 1.08 : 0.94)
            Text(text).font(.subheadline).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .glassEffect(.regular, in: .capsule)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.9).repeatForever()) { pulse = true }
        }
    }
}

struct ErrorNote: View {
    let message: String
    let showSettings: Bool
    let openSettings: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.circle").foregroundStyle(Theme.accent)
            VStack(alignment: .leading, spacing: 8) {
                Text(message).font(.subheadline)
                if showSettings {
                    Button("Open Settings", action: openSettings)
                        .buttonStyle(.glass)
                        .controlSize(.small)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface, in: .rect(cornerRadius: 18))
    }
}

struct EmptyChat: View {
    let title: String
    let isLesson: Bool
    let language: String?
    let onPick: (String) -> Void

    private var suggestions: [String] {
        isLesson
            ? ["Let's start this lesson", "Quiz me on what I know", "Go slower, I'm brand new"]
            : ["Hi! I'm new to \(language ?? "this language")", "Teach me a phrase for today", "What should I work on?"]
    }

    var body: some View {
        VStack(spacing: 18) {
            TomoMark(size: 84)
                .padding(.top, 60)
            VStack(spacing: 6) {
                Text(title).font(.title2.weight(.semibold))
                Text(isLesson ? "Tomo has read your notes and is ready." : "Talk about anything. Tomo remembers what matters.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            VStack(spacing: 10) {
                ForEach(suggestions, id: \.self) { suggestion in
                    Button(suggestion) { onPick(suggestion) }
                        .buttonStyle(.glass)
                }
            }
            .padding(.top, 6)
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 40)
    }
}
