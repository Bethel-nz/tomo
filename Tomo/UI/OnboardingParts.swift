import SwiftUI

// MARK: - Intro carousel

/// Three short pages, each with a glass card floating above a headline and one line.
struct IntroCarousel: View {
    let onStart: () -> Void
    @State private var page = 0

    private struct Page {
        let headline: String
        let line: String
    }

    private let pages = [
        Page(headline: "A tutor that\nremembers you", line: "Tomo keeps notes on what you know and what trips you up."),
        Page(headline: "Lessons shaped\naround you", line: "Your path rewrites itself as you learn, one small step at a time."),
        Page(headline: "Talk your way\ninto a language", line: "Pick the one you're learning. Tomo meets you where you are."),
    ]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                HStack(spacing: 8) {
                    TomoMark(size: 24)
                    Text("Tomo").font(.headline)
                }
                Spacer()
                Button("Skip", action: onStart)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 10)
            }
            .padding(.horizontal, 20)
            .frame(height: 52)

            TabView(selection: $page) {
                ForEach(pages.indices, id: \.self) { index in
                    IntroPage(headline: pages[index].headline, line: pages[index].line) {
                        switch index {
                        case 0: NotesCard()
                        case 1: PathCard()
                        default: GreetingCard()
                        }
                    }
                    .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            HStack(spacing: 7) {
                ForEach(pages.indices, id: \.self) { index in
                    Capsule()
                        .fill(index == page ? Theme.accent : Color.white.opacity(0.2))
                        .frame(width: index == page ? 22 : 7, height: 7)
                }
            }
            .animation(.snappy, value: page)
            .padding(.bottom, 24)
            .accessibilityElement()
            .accessibilityLabel("Page \(page + 1) of \(pages.count)")

            Button(page == pages.count - 1 ? "Get started" : "Next") {
                if page == pages.count - 1 {
                    onStart()
                } else {
                    withAnimation(.snappy) { page += 1 }
                }
            }
            .buttonStyle(.pill)
            .contentTransition(.identity)
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
        }
    }
}

private struct IntroPage<Card: View>: View {
    let headline: String
    let line: String
    @ViewBuilder let card: () -> Card

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var floating = false

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 12)
            ZStack {
                // The accent glow the glass bends: the card's only color.
                Circle()
                    .fill(Theme.accent.opacity(0.35))
                    .frame(width: 210, height: 210)
                    .blur(radius: 70)
                    .offset(x: 50, y: 30)
                card()
                    .padding(20)
                    .frame(width: 270, alignment: .leading)
                    .glassEffect(.regular, in: .rect(cornerRadius: 28))
                    .offset(y: floating ? -9 : 9)
                    .rotationEffect(.degrees(floating ? -1.5 : 1.5))
            }
            .frame(height: 300)
            .accessibilityHidden(true)
            Spacer(minLength: 12)
            VStack(spacing: 12) {
                Text(headline)
                    .font(.system(size: 32, weight: .semibold))
                    .multilineTextAlignment(.center)
                Text(line)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 36)
            }
            .padding(.bottom, 32)
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) { floating = true }
        }
    }
}

private struct NotesCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Tomo remembers")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            row("You love football and cooking")
            row("The past tense still trips you up")
            row("Next time: ordering food")
        }
    }

    private func row(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Circle().fill(Theme.accent).frame(width: 6, height: 6)
            Text(text).font(.subheadline)
        }
    }
}

private struct PathCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            node(symbol: "checkmark", title: "Hello and goodbye", detail: "Done", current: false)
            node(symbol: "bubble.left.fill", title: "Food and ordering", detail: "Up next", current: true)
            node(symbol: "lock.fill", title: "Getting around", detail: nil, current: false)
        }
    }

    private func node(symbol: String, title: String, detail: String?, current: Bool) -> some View {
        HStack(spacing: 14) {
            ZStack {
                if current { GlowRing().frame(width: 42, height: 42) }
                Circle().fill(Color.white.opacity(0.1)).frame(width: 34, height: 34)
                Image(systemName: symbol)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(current ? Theme.accent : detail == nil ? .secondary : .primary)
            }
            .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.subheadline.weight(current ? .semibold : .regular))
                    .foregroundStyle(detail == nil ? .secondary : .primary)
                if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
            }
        }
    }
}

/// A greeting bubble that cycles through languages.
private struct GreetingCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var index = 0
    private let greetings = ["¡Hola!", "Bonjour !", "こんにちは", "안녕하세요", "Ciao!", "Hallo!", "Привет!", "你好！", "Olá!", "नमस्ते"]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                TomoMark(size: 18)
                Text("Tomo").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            Text(greetings[index])
                .font(.system(size: 30, weight: .semibold, design: .rounded))
                .id(index)
                .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.push(from: .bottom))
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .clipped()
            HStack {
                Spacer()
                Text("Hi! I'm ready.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.onAccent)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Theme.accent, in: .rect(cornerRadius: 14))
            }
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1.8))
                withAnimation(.snappy(duration: 0.4)) { index = (index + 1) % greetings.count }
            }
        }
    }
}

// MARK: - Level field

/// A field of dots with a soft light in it. Drag the light to say where you are:
/// right is how much you understand, up is how much you can say. No frame, no labels:
/// the dots dissolve at the edges and swell around the light.
struct LevelField: View {
    @Binding var assessment: SelfAssessment
    @State private var dragging = false

    private let columns = 11
    private let rows = 11
    private let inset = 0.07

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let light = CGPoint(x: assessment.understanding * size.width,
                                y: (1 - assessment.speaking) * size.height)
            ZStack {
                // The glow, unclipped, so it bleeds into the backdrop rather than filling a box.
                Circle()
                    .fill(Theme.accent.opacity(dragging ? 0.42 : 0.32))
                    .frame(width: size.width * 0.7, height: size.width * 0.7)
                    .blur(radius: size.width * 0.16)
                    .position(light)

                Canvas { context, canvas in
                    let reach = canvas.width * 0.36
                    for column in 0..<columns {
                        for row in 0..<rows {
                            let point = CGPoint(x: (CGFloat(column) + 0.5) / CGFloat(columns) * canvas.width,
                                                y: (CGFloat(row) + 0.5) / CGFloat(rows) * canvas.height)
                            let near = max(0, 1 - hypot(point.x - light.x, point.y - light.y) / reach)
                            let radius = 1.4 + 2.6 * near * near
                            context.fill(
                                Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius,
                                                       width: radius * 2, height: radius * 2)),
                                with: .color(.white.opacity(0.14 + 0.7 * near)))
                        }
                    }
                }
                .mask {
                    RadialGradient(colors: [.black, .black, .clear], center: .center,
                                   startRadius: 0, endRadius: size.width * 0.66)
                }

                // The light itself: a bright core in a soft halo.
                ZStack {
                    Circle()
                        .fill(Theme.accent.opacity(0.22))
                        .frame(width: 58, height: 58)
                    Circle()
                        .fill(Theme.accent)
                        .frame(width: 16, height: 16)
                        .shadow(color: Theme.accent, radius: 10)
                }
                .scaleEffect(dragging ? 1.18 : 1)
                .animation(.spring(response: 0.3, dampingFraction: 0.7), value: dragging)
                .position(light)
            }
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        dragging = true
                        assessment = SelfAssessment(
                            understanding: clamp(value.location.x / size.width),
                            speaking: clamp(1 - value.location.y / size.height))
                    }
                    .onEnded { _ in dragging = false })
        }
        .accessibilityElement()
        .accessibilityLabel("Your level")
        .accessibilityValue("\(assessment.level.title). \(assessment.level.detail)")
        .accessibilityAdjustableAction { direction in
            let step = direction == .increment ? 0.2 : -0.2
            assessment = SelfAssessment(understanding: clamp(assessment.understanding + step),
                                        speaking: clamp(assessment.speaking + step))
        }
    }

    private func clamp(_ value: Double) -> Double {
        min(1 - inset, max(inset, value))
    }
}

// MARK: - Minute ticks

/// A horizontal ruler: a tick per minute, a long one every five, snapping to fives under a fixed marker.
struct MinuteTicks: View {
    @Binding var minutes: Int
    @State private var position: Int?

    private let values = Array(stride(from: 5, through: 60, by: 5))
    private let groupWidth: CGFloat = 70

    var body: some View {
        GeometryReader { geo in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(values, id: \.self) { value in
                        group(value)
                            .frame(width: groupWidth)
                            .id(value)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $position, anchor: .center)
            .contentMargins(.horizontal, (geo.size.width - groupWidth) / 2, for: .scrollContent)
            .overlay(alignment: .top) {
                Capsule()
                    .fill(Theme.accent)
                    .frame(width: 4, height: 46)
                    .offset(y: -6)
                    .allowsHitTesting(false)
            }
            .mask {
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.25),
                                       .init(color: .black, location: 0.75), .init(color: .clear, location: 1)],
                               startPoint: .leading, endPoint: .trailing)
            }
        }
        .frame(height: 72)
        .onAppear { position = minutes }
        .onChange(of: position) {
            if let position { minutes = position }
        }
        .sensoryFeedback(.selection, trigger: minutes)
        .accessibilityElement()
        .accessibilityLabel("Minutes a day")
        .accessibilityValue("\(minutes) minutes")
        .accessibilityAdjustableAction { direction in
            let next = minutes + (direction == .increment ? 5 : -5)
            guard values.contains(next) else { return }
            minutes = next
            withAnimation(.snappy) { position = next }
        }
    }

    /// Two minor ticks, the major tick for `value` in the middle, two minor ticks.
    private func group(_ value: Int) -> some View {
        HStack(spacing: 0) {
            ForEach(0..<5, id: \.self) { index in
                let major = index == 2
                Capsule()
                    .fill(Color.white.opacity(major ? 0.75 : 0.25))
                    .frame(width: major ? 2.5 : 1.5, height: major ? 34 : 18)
                    .frame(width: groupWidth / 5, height: 34, alignment: .top)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .overlay(alignment: .bottom) {
            Text("\(value)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(value == minutes ? .primary : .secondary)
        }
    }
}

// MARK: - Coach intro

/// A phone outline around a preview of the chat that fades into the backdrop toward the bottom,
/// so it reads as a glimpse rather than a framed box.
struct PhoneFrame<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .padding(.horizontal, 12)
            .padding(.top, 46)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Color.white.opacity(0.04), in: .rect(cornerRadius: 38))
            .overlay(alignment: .top) {
                Capsule().fill(.black).frame(width: 72, height: 22).padding(.top, 11)
            }
            .overlay { RoundedRectangle(cornerRadius: 38).strokeBorder(Color.white.opacity(0.14), lineWidth: 1.5) }
            .mask {
                LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.6),
                                       .init(color: .clear, location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
            .accessibilityElement(children: .combine)
    }
}

/// The first few lines of a lesson, appearing one by one.
struct ChatPreview: View {
    let language: Language
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0

    private var lines: [(tomo: Bool, text: String)] {
        let hello = language.hello.isEmpty ? "Let's start with hello in \(language.name)." : language.hello
        let reply = language.reply.isEmpty ? "Hi! I'm Alex." : language.reply
        return [
            (true, hello),
            (true, "Try answering: tell me your name."),
            (false, reply),
            (true, "Perfect. That's lesson one started."),
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                if index < shown {
                    bubble(line.text, tomo: line.tomo)
                        .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.opacity.combined(with: .offset(y: 10)).combined(with: .scale(scale: 0.96, anchor: .bottom)))
                }
            }
            if shown >= lines.count {
                Text("Tomo will remember that")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 4)
                    .transition(.opacity)
            }
        }
        .task {
            for step in 1...(lines.count + 1) {
                try? await Task.sleep(for: .milliseconds(step == 1 ? 300 : 900))
                withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { shown = step }
            }
        }
    }

    private func bubble(_ text: String, tomo: Bool) -> some View {
        HStack {
            if !tomo { Spacer(minLength: 28) }
            Text(text)
                .font(.footnote)
                .foregroundStyle(tomo ? Color.white : Theme.onAccent)
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .background(tomo ? Theme.assistantBubble : Theme.accent, in: .rect(cornerRadius: 14))
            if tomo { Spacer(minLength: 28) }
        }
    }
}

/// How Tomo coaches, one line at a time. Swipe for the next; no cards, no icons.
struct CoachTips: View {
    let minutes: Int
    @State private var page = 0

    private var tips: [(title: String, line: String)] {
        [
            ("Tomo remembers you", "What you know, what trips you up, and what you care about."),
            ("Your path, rewritten", "Lessons change as you learn. Nothing is fixed."),
            ("Cards you earn", "Words worth keeping become cards you can flip anytime."),
            ("\(minutes) minutes a day", "Each lesson fits in the time you set."),
        ]
    }

    var body: some View {
        VStack(spacing: 12) {
            TabView(selection: $page) {
                ForEach(tips.indices, id: \.self) { index in
                    VStack(spacing: 6) {
                        Text(tips[index].title).font(.headline)
                        Text(tips[index].line)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, 24)
                    .accessibilityElement(children: .combine)
                    .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            HStack(spacing: 6) {
                ForEach(tips.indices, id: \.self) { index in
                    Circle()
                        .fill(index == page ? Theme.accent : Color.white.opacity(0.2))
                        .frame(width: 6, height: 6)
                }
            }
            .animation(.snappy, value: page)
            .accessibilityHidden(true)
        }
    }
}
