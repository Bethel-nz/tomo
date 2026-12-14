import SwiftUI

/// Black with one teal glow, white type, and one accent on the glow's own hue (OKLCH 206°).
/// No second hue, except the rainbow GlowRing that marks the current lesson.
enum Theme {
    /// The one accent: OKLCH(0.82 0.13 206). Keep in step with AccentColor and the app icon.
    static let accent = Color(red: 0.215, green: 0.861, blue: 0.932)
    /// Text and icons that sit on the accent (12.6:1).
    static let onAccent = Color.black
    /// The glow in the top corner: the same hue, deep.
    static let glow = Color(red: 0.05, green: 0.22, blue: 0.24)
    static let surface = Color.white.opacity(0.07)
    static let assistantBubble = Color.white.opacity(0.08)
}

/// The app's two-tone ground: black, with the teal glow rising from the top-trailing corner.
struct Backdrop: View {
    var body: some View {
        ZStack {
            Color.black
            RadialGradient(colors: [Theme.glow.opacity(0.6), .clear],
                           center: .topTrailing, startRadius: 0, endRadius: 460)
        }
        .ignoresSafeArea()
    }
}

/// Tomo's one mark: a single speech bubble in the accent. The app icon is the same shape on black.
struct TomoMark: View {
    var size: CGFloat = 40

    var body: some View {
        BubbleShape()
            .fill(Theme.accent)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// A round bubble with a short tail at the lower left, drawn in a unit square.
/// The app icon (Assets/AppIcon) is rendered from the same geometry.
struct BubbleShape: Shape {
    func path(in rect: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height)
        }
        let r = 0.40 * min(rect.width, rect.height)
        let center = p(0.54, 0.46)
        let circle = Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
        var tail = Path()
        tail.move(to: p(0.25, 0.62))
        tail.addQuadCurve(to: p(0.11, 0.91), control: p(0.23, 0.82))
        tail.addQuadCurve(to: p(0.45, 0.83), control: p(0.30, 0.90))
        tail.closeSubpath()
        // Union, so the overlap stays filled whichever way each piece winds.
        return circle.union(tail)
    }
}

/// The halo around the current lesson: the one place the app allows more than its accent, so the
/// lesson that's yours right now is unmistakable. Static on purpose: calm, and no battery spent idling.
/// `progress` below 1 draws it partway round, so it can sweep itself closed as a cue.
struct GlowRing: View {
    var progress: CGFloat = 1

    var body: some View {
        Circle()
            .trim(from: 0, to: progress)
            .stroke(AngularGradient(colors: [.cyan, .blue, .purple, .pink, .orange, .cyan], center: .center),
                    style: StrokeStyle(lineWidth: 7, lineCap: .round))
            .blur(radius: 9)
            .opacity(0.85)
            .rotationEffect(.degrees(-40))
    }
}

/// The primary action: an accent capsule with black text. Dims to a quiet gray when disabled.
struct PillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PillBody(configuration: configuration)
    }

    private struct PillBody: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(.body.weight(.semibold))
                .foregroundStyle(isEnabled ? Theme.onAccent : Color.white.opacity(0.35))
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background(isEnabled ? Theme.accent : Color.white.opacity(0.1), in: .capsule)
                .contentShape(.capsule)
                .scaleEffect(configuration.isPressed ? 0.97 : 1)
                .animation(.snappy(duration: 0.2), value: configuration.isPressed)
                .animation(.easeOut(duration: 0.2), value: isEnabled)
        }
    }
}

extension ButtonStyle where Self == PillButtonStyle {
    static var pill: PillButtonStyle { PillButtonStyle() }
}

extension String {
    /// Inline Markdown (bold, italics, code) with line breaks kept.
    var markdown: AttributedString {
        (try? AttributedString(markdown: self, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(self)
    }
}
