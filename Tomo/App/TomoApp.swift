import SwiftUI

@main
struct TomoApp: App {
    @State private var app = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(app)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
        }
    }
}

/// Setup behaves like a full-screen sheet over the home screen: home sits pushed back and dimmed
/// beneath it, setup leaves downward the way it came, and home settles forward as it goes.
struct RootView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            HomeView()
                .scaleEffect(app.onboarded || reduceMotion ? 1 : 0.92)
                .overlay { Color.black.opacity(app.onboarded ? 0 : 0.6).allowsHitTesting(false) }
                // Hidden from VoiceOver and touches while setup covers it.
                .accessibilityHidden(!app.onboarded)
                .allowsHitTesting(app.onboarded)
            if !app.onboarded {
                OnboardingView()
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom))
                    .zIndex(1)
            }
        }
        .background(.black)
        // Critically damped: a handover, not a flourish.
        .animation(reduceMotion ? .easeInOut(duration: 0.3) : .spring(response: 0.6, dampingFraction: 1),
                   value: app.onboarded)
        .sensoryFeedback(trigger: app.onboarded) { _, done in done ? .success : nil }
    }
}
