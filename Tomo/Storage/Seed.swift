import Foundation

/// First-launch notes. After this, the agent owns these files and rewrites them as it learns the learner.
enum Seed {
    static func ifEmpty(_ workspace: Workspace) {
        guard workspace.all().isEmpty else { return }
        for (path, content) in files {
            _ = try? workspace.write(path, content: content)
        }
    }

    static let files: [(String, String)] = [
        ("/learner/profile.md", """
        # Learner profile
        Tomo keeps this current. Facts about the learner, not lesson content.

        - Language: Japanese
        - Level: beginner (assumed, confirm in the first chat)
        - Native language: unknown
        - Goals: unknown
        - Interests: unknown
        - How they like to learn: unknown
        """),
        ("/learner/weak-spots.md", """
        # Weak spots
        Nothing yet. Each entry: the item, what goes wrong, one example, last seen date.
        Remove an entry once the learner gets it right a few times in a row.
        """),
        ("/lessons/01-five-vowels.md", """
        # Five vowels
        status: current

        Goal: read and say あ い う え お (a i u e o).
        - Shapes and a memory hook for each
        - Short, pure vowel sounds
        - First words: あい (love), いえ (house), うえ (above), あお (blue)
        """),
        ("/lessons/02-the-k-row.md", """
        # The K row
        status: locked

        Goal: か き く け こ.
        - Words: あか (red), いけ (pond), こえ (voice), えき (station)
        """),
        ("/lessons/03-s-and-t-rows.md", """
        # S and T rows
        status: locked

        Goal: さ し す せ そ, た ち つ て と. Watch し (shi), ち (chi), つ (tsu).
        - Words: すし, あさ (morning), した (below), くつ (shoes)
        """),
        ("/lessons/04-n-and-h-rows.md", """
        # N and H rows
        status: locked

        Goal: な に ぬ ね の, は ひ ふ へ ほ. ふ is between "fu" and "hu".
        - Words: ねこ (cat), はな (flower), ひと (person), ふね (boat)
        """),
        ("/lessons/05-m-y-r-rows.md", """
        # M, Y and R rows
        status: locked

        Goal: ま み む め も, や ゆ よ, ら り る れ ろ. The Japanese r is a light tap.
        - Words: やま (mountain), ゆき (snow), くるま (car), よる (night)
        """),
        ("/lessons/06-w-and-n.md", """
        # W and ん
        status: locked

        Goal: わ, を (particle "o"), ん.
        - Words: わたし (I), ほん (book), にほん (Japan), みかん (mandarin)
        """),
        ("/lessons/07-little-marks.md", """
        # Little marks, new sounds
        status: locked

        Goal: dakuten ゛ and handakuten ゜: が ざ だ ば ぱ.
        - Words: ごはん (rice, meal), ともだち (friend), かぞく (family), えんぴつ (pencil)
        """),
        ("/lessons/08-first-real-words.md", """
        # First real words
        status: locked

        Goal: small っ and ゃ ゅ ょ, then read whole greetings.
        - Words: きって (stamp), しゃしん (photo), おはよう, ありがとう
        """),
    ]
}
