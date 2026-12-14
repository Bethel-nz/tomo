import Foundation

/// A language the learner can pick. Anything else can be typed in; it gets a plain entry.
struct Language: Hashable, Identifiable {
    let name: String
    let native: String
    /// One character that stands for the language on the home screen.
    let glyph: String
    /// A script to learn early, for learners who can't read it yet.
    let script: String?
    /// Tomo's first line in this language, and a learner's reply, for the onboarding preview.
    let hello: String
    let reply: String

    var id: String { name }

    static let common: [Language] = [
        Language(name: "Spanish", native: "Español", glyph: "ñ", script: nil,
                 hello: "¡Hola! ¿Cómo te llamas?", reply: "Me llamo Alex."),
        Language(name: "French", native: "Français", glyph: "é", script: nil,
                 hello: "Bonjour ! Comment tu t'appelles ?", reply: "Je m'appelle Alex."),
        Language(name: "German", native: "Deutsch", glyph: "ß", script: nil,
                 hello: "Hallo! Wie heißt du?", reply: "Ich heiße Alex."),
        Language(name: "Italian", native: "Italiano", glyph: "è", script: nil,
                 hello: "Ciao! Come ti chiami?", reply: "Mi chiamo Alex."),
        Language(name: "Portuguese", native: "Português", glyph: "ã", script: nil,
                 hello: "Olá! Como você se chama?", reply: "Eu me chamo Alex."),
        Language(name: "Japanese", native: "日本語", glyph: "あ", script: "hiragana and katakana",
                 hello: "こんにちは！お名前は？", reply: "アレックスです。"),
        Language(name: "Korean", native: "한국어", glyph: "한", script: "Hangul",
                 hello: "안녕하세요! 이름이 뭐예요?", reply: "저는 알렉스예요."),
        Language(name: "Mandarin Chinese", native: "中文", glyph: "中", script: "pinyin and tones",
                 hello: "你好！你叫什么名字？", reply: "我叫 Alex。"),
        Language(name: "Arabic", native: "العربية", glyph: "ع", script: "the Arabic alphabet",
                 hello: "مرحبا! ما اسمك؟", reply: "اسمي أليكس."),
        Language(name: "Hindi", native: "हिन्दी", glyph: "अ", script: "Devanagari",
                 hello: "नमस्ते! आपका नाम क्या है?", reply: "मेरा नाम एलेक्स है।"),
        Language(name: "Russian", native: "Русский", glyph: "Я", script: "Cyrillic",
                 hello: "Привет! Как тебя зовут?", reply: "Меня зовут Алекс."),
        Language(name: "English", native: "English", glyph: "Aa", script: nil,
                 hello: "Hi! What's your name?", reply: "I'm Alex."),
    ]

    /// A listed language by name, or a plain entry for one the learner typed in.
    static func named(_ name: String) -> Language {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return common.first { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }
            ?? Language(name: trimmed, native: trimmed, glyph: String(trimmed.prefix(1)).uppercased(),
                        script: nil, hello: "", reply: "")
    }
}

/// Where the learner says they are, from the ring they place during setup.
enum StartingLevel: Int, CaseIterable, Identifiable {
    case brandNew, beginner, gettingBy, conversational, confident

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .brandNew: "Brand new"
        case .beginner: "Beginner"
        case .gettingBy: "Getting by"
        case .conversational: "Conversational"
        case .confident: "Confident"
        }
    }

    var detail: String {
        switch self {
        case .brandNew: "I don't know any of it yet"
        case .beginner: "I know a few words and phrases"
        case .gettingBy: "I can handle simple, everyday things"
        case .conversational: "I can hold a conversation, with gaps"
        case .confident: "I'm comfortable and want polish"
        }
    }
}

/// The ring's spot on the setup grid. Both axes run 0 to 1: x is how much they understand,
/// y is how much they can say (up is more).
struct SelfAssessment: Equatable {
    var understanding: Double
    var speaking: Double

    static let start = SelfAssessment(understanding: 0.16, speaking: 0.16)

    var level: StartingLevel {
        let score = (understanding + speaking) / 2
        return StartingLevel(rawValue: min(4, max(0, Int(score * 5)))) ?? .brandNew
    }

    var profileLine: String {
        "\(level.title) (“\(level.detail)”). Understands \(Self.understands(understanding)), speaks \(Self.speaks(speaking))"
    }

    private static func understands(_ v: Double) -> String {
        v < 0.25 ? "very little" : v < 0.5 ? "some" : v < 0.75 ? "a fair amount" : "most things"
    }

    private static func speaks(_ v: Double) -> String {
        v < 0.25 ? "a few words at most" : v < 0.5 ? "in simple sentences" : v < 0.75 ? "in everyday conversation" : "freely"
    }
}

/// The first lesson path for a language. Tomo rewrites it as soon as it knows the learner.
enum StarterPath {
    static func files(for language: Language) -> [(String, String)] {
        let name = language.name
        var lessons: [(title: String, plan: String)] = [
            ("Hello and goodbye",
             "Goal: greet someone, introduce yourself and say goodbye in \(name).\n- Greetings for different times of day\n- \"My name is…\", \"Nice to meet you\"\n- How formal to be, and with whom"),
        ]
        if let script = language.script {
            lessons.append(("Reading \(script)",
                            "Goal: start reading \(script), a few characters at a time.\n- Shapes and sounds, with a memory hook for each\n- Read real words as soon as possible\n- Split this into more lessons if the learner needs them"))
        }
        lessons += [
            ("Sounds that are new to you",
             "Goal: hear and say the sounds of \(name) that don't exist in the learner's own language.\n- Minimal pairs to tell them apart\n- Short words to practice each one"),
            ("Numbers, prices and time",
             "Goal: count, ask how much something costs, and tell the time.\n- Numbers 1 to 100\n- \"How much is…?\", \"What time is it?\""),
            ("Food and ordering",
             "Goal: order in a café or restaurant.\n- Asking for things politely\n- Food and drink words the learner actually wants"),
            ("Getting around",
             "Goal: ask for directions and use transport.\n- Where is…? Left, right, straight on\n- Tickets, stations, addresses"),
            ("Talking about yourself",
             "Goal: talk about work, home, family and interests.\n- Present tense in practice\n- Questions to keep a conversation going"),
            ("Yesterday and tomorrow",
             "Goal: talk about what happened and what's planned.\n- The most useful past and future forms\n- Days, weeks and time words"),
            ("Your first real conversation",
             "Goal: a five-minute conversation, with Tomo playing someone the learner might really meet.\n- Review the weak spots first"),
        ]
        return lessons.enumerated().map { index, lesson in
            let slug = lesson.title.lowercased()
                .components(separatedBy: CharacterSet.alphanumerics.inverted)
                .filter { !$0.isEmpty }
                .prefix(4)
                .joined(separator: "-")
            let path = String(format: "/lessons/%02d-%@.md", index + 1, slug)
            let status = index == 0 ? "current" : "locked"
            return (path, "# \(lesson.title)\nstatus: \(status)\n\n\(lesson.plan)")
        }
    }
}
