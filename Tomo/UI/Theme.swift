import SwiftUI

enum Theme {
    static let accent = Color(red: 0.40, green: 0.85, blue: 0.95)
    static let userBubble = Color(red: 0.17, green: 0.38, blue: 1.0)
    static let assistantBubble = Color.white.opacity(0.08)
    static let paper = Color(red: 0.985, green: 0.98, blue: 0.97)
}

/// Tomo's mark: two overlapping glossy bubbles.
struct TomoMark: View {
    var size: CGFloat = 40

    var body: some View {
        ZStack {
            bubble.offset(x: -size * 0.16, y: -size * 0.13)
            bubble.offset(x: size * 0.16, y: size * 0.13)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var bubble: some View {
        let d = size * 0.64
        return Circle()
            .fill(RadialGradient(
                colors: [.white, Color(white: 0.62), Color(white: 0.16)],
                center: UnitPoint(x: 0.34, y: 0.24), startRadius: 0, endRadius: d * 0.8))
            .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: max(0.5, size / 120)))
            .shadow(color: .black.opacity(0.45), radius: d * 0.08, y: d * 0.05)
            .frame(width: d, height: d)
    }
}

/// A soft color halo behind the current lesson. Static on purpose: calm, and no battery spent idling.
struct GlowRing: View {
    var body: some View {
        Circle()
            .stroke(AngularGradient(colors: [.cyan, .blue, .purple, .pink, .orange, .cyan], center: .center),
                    lineWidth: 7)
            .blur(radius: 9)
            .opacity(0.85)
            .rotationEffect(.degrees(-40))
    }
}

extension String {
    /// Inline Markdown (bold, italics, code) with line breaks kept.
    var markdown: AttributedString {
        (try? AttributedString(markdown: self, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(self)
    }
}
