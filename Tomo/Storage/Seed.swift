import Foundation

/// First-launch notes. The lesson path is written at the end of setup, once the learner has
/// picked a language (`StarterPath`). After that, the agent owns these files and rewrites them.
enum Seed {
    static func ifEmpty(_ workspace: Workspace) {
        guard workspace.all().isEmpty else { return }
        _ = try? workspace.write("/learner/profile.md", content: profile)
        _ = try? workspace.write("/learner/weak-spots.md", content: weakSpots)
    }

    static let profile = """
        # Learner profile
        Tomo keeps this current. Facts about the learner, not lesson content.

        - Learning: not chosen yet
        - Level: unknown
        - Native language: unknown
        - Goals: unknown
        - Interests: unknown
        - How they like to learn: unknown
        """

    static let weakSpots = """
        # Weak spots
        Nothing yet. Each entry: the item, what goes wrong, one example, last seen date.
        Remove an entry once the learner gets it right a few times in a row.
        """
}
