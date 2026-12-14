import SwiftUI

/// A card with the word on a dark face and a small accent dot in the corner. Tap, and the dot
/// grows into a circle that floods the card with the accent, carrying the meaning in black.
/// Tap again and it drains back into the dot.
struct FlashcardView: View {
    let card: Flashcard
    var caption: String?
    var large = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealed = false

    private var radius: CGFloat { large ? 34 : 24 }
    private var inset: CGFloat { large ? 30 : 22 }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let dot = CGPoint(x: size.width - inset, y: size.height - inset)
            // Far enough to cover the opposite corner.
            let cover = hypot(dot.x, dot.y) + 4

            ZStack {
                face(card.front, detail: nil, ink: .white)
                    .background(Color.white.opacity(0.08))

                face(card.back, detail: card.note, ink: Theme.onAccent)
                    .background(Theme.accent)
                    .mask {
                        if reduceMotion {
                            Rectangle().opacity(revealed ? 1 : 0)
                        } else {
                            Circle()
                                .frame(width: revealed ? cover * 2 : 0, height: revealed ? cover * 2 : 0)
                                .position(dot)
                        }
                    }

                Circle()
                    .fill(Theme.accent)
                    .frame(width: large ? 14 : 10, height: large ? 14 : 10)
                    .position(dot)
                    .opacity(revealed ? 0 : 1)
            }
            .clipShape(.rect(cornerRadius: radius))
        }
        .contentShape(.rect(cornerRadius: radius))
        .onTapGesture {
            withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.55, dampingFraction: 1)) {
                revealed.toggle()
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: revealed)
        .accessibilityElement()
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(card.front)
        .accessibilityValue(revealed ? [card.back, card.note].compactMap { $0 }.joined(separator: ". ") : "")
        .accessibilityHint(revealed ? "Double-tap to hide the meaning" : "Double-tap to reveal the meaning")
    }

    private func face(_ text: String, detail: String?, ink: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(text)
                .font(.system(size: large ? 40 : 26, weight: .semibold))
                .tracking(large ? -0.6 : -0.3)
                .lineLimit(large ? 4 : 2)
                .minimumScaleFactor(0.6)
            if let detail {
                Text(detail)
                    .font(large ? .body : .footnote)
                    .opacity(0.7)
                    .lineLimit(large ? 4 : 2)
            }
            Spacer(minLength: 0)
            if let caption {
                Text(caption)
                    .font(.footnote.weight(.medium))
                    .opacity(0.35)
            }
        }
        .foregroundStyle(ink)
        .padding(large ? 28 : 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// Every card the learner has earned for the language they're learning, one at a time.
struct DeckView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var order: [Flashcard] = []
    @State private var current: Int64?

    private var position: Int {
        (order.firstIndex { $0.id == current } ?? 0) + 1
    }

    var body: some View {
        ZStack {
            Backdrop()
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Your cards").font(.title2.weight(.semibold))
                        Text(order.isEmpty ? "None yet" : "\(position) of \(order.count)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .contentTransition(.numericText())
                    }
                    Spacer()
                    Button("Done") { dismiss() }
                        .font(.body.weight(.medium))
                }
                .padding(.horizontal, 24)
                .padding(.top, 24)

                if order.isEmpty {
                    empty
                } else {
                    deck
                    Button("Shuffle") {
                        withAnimation(.snappy) {
                            order.shuffle()
                            current = order.first?.id
                        }
                    }
                    .font(.body.weight(.medium))
                    .padding(.horizontal, 22)
                    .frame(height: 44)
                    .glassEffect(.regular.interactive(), in: .capsule)
                    .padding(.bottom, 12)
                    .disabled(order.count < 2)
                }
            }
        }
        .onAppear {
            order = app.deck
            current = order.first?.id
        }
    }

    private var deck: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 14) {
                ForEach(order) { card in
                    FlashcardView(card: card, caption: app.language?.name, large: true)
                        .containerRelativeFrame(.horizontal)
                        .scrollTransition(axis: .horizontal) { content, phase in
                            content
                                .scaleEffect(phase.isIdentity ? 1 : 0.92)
                                .opacity(phase.isIdentity ? 1 : 0.5)
                        }
                        .id(card.id)
                }
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $current)
        .contentMargins(.horizontal, 24, for: .scrollContent)
        .padding(.vertical, 28)
        .frame(maxHeight: .infinity)
    }

    private var empty: some View {
        VStack(spacing: 10) {
            Spacer()
            Text("No cards yet").font(.title3.weight(.semibold))
            Text("When you meet a word worth keeping, Tomo hands you a card for it. They collect here.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 48)
            Spacer()
            Spacer()
        }
    }
}
