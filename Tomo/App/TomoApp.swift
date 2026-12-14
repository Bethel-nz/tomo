import SwiftUI

@main
struct TomoApp: App {
    @State private var app = AppModel()

    var body: some Scene {
        WindowGroup {
            ZStack {
                HomeView()
                    // Hidden from VoiceOver and touches while onboarding covers it.
                    .accessibilityHidden(!app.onboarded)
                    .allowsHitTesting(app.onboarded)
                if !app.onboarded {
                    OnboardingView()
                        .transition(.opacity)
                        .zIndex(1)
                }
            }
            .animation(.easeInOut(duration: 0.5), value: app.onboarded)
            .environment(app)
            .preferredColorScheme(.dark)
            .tint(Theme.accent)
        }
    }
}
