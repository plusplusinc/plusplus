import Foundation

/// What the words around a plan's exercises mean: a day, a section, a tip, a superset.
enum PlanWords {
    enum Heading: Equatable {
        case workout(String)
        /// "Warm-up", "Main lifts": part of the workout it is in.
        case section
        /// "Tips", "Progression": what follows is about the plan, not in it.
        case talk
        case restDay
        /// When it was done, which a plan has no use for.
        case date
    }

    /// One exercise of a line that may hold several.
    struct Piece: Equatable {
        var text: String
        /// "A" of "A1.", shared by its superset.
        var group: String?
        /// Joined to the exercise before it.
        var joins = false
        /// "Set 2: 145 lb x 6".
        var isSet = false
        /// Only a slash joined it.
        var isGuessedTogether = false
    }

    // MARK: Numbers said as words

    static let numbers = [
        "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8,
        "nine": 9, "ten": 10, "eleven": 11, "twelve": 12, "fifteen": 15, "twenty": 20,
        "thirty": 30, "forty": 40, "forty-five": 45, "sixty": 60, "ninety": 90,
    ]

    /// "Three sets of ten" with its numbers as digits; "one-arm row" as it is. Labels put before
    /// a number go after it, "Sets: 3" as "3 sets", which is how the rest of the reader reads.
    static func withDigits(_ line: String) -> String {
        var text = line.replacing(/\b(?:once)\b/.ignoresCase(), with: "1 sets")
            .replacing(/\btwice\b/.ignoresCase(), with: "2 sets")
        text = withoutSetNumbers(text)
        let word = #/
            \b(forty-five|one(?=\s+(?:set|rep|round|min|sec|mile|hour))|
            two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|fifteen|
            twenty|thirty|forty|sixty|ninety)\b(?![\s-]*(?:arm|leg|hand|side|dumbbell|db|foot))
        /#
        text = text.replacing(word.ignoresCase().wordBoundaryKind(.simple)) { match in
            numbers[match.1.lowercased()].map(String.init) ?? String(match.0)
        }
        let label = #/
            (\d\s*)?\b(sets?|reps?|rounds?)\s*[:=]\s*(\d+(?:\s*(?:-|to)\s*\d+)?)(?!\s*(?:sets?|
            reps?|x)\b|\d)
        /#
        text = text.replacing(label.ignoresCase().wordBoundaryKind(.simple)) { match in
            match.1 == nil ? "\(match.3) \(match.2)" : String(match.0)
        }
        // "30-second plank".
        text = text.replacing(#/
            (\d)-(?=(?:sec|second|min|minute|rep|lb|pound|kg|mile|meter|m|km)s?\b)
        /#, with: { "\($0.1) " })
        let load = /\b(?:weight|load)\s*[:=]\s*(?=\d)/
        text = text.replacing(load.ignoresCase().wordBoundaryKind(.simple), with: "@ ")
        return text.replacing(/\b(?:1|one)[ -](arm|leg)(?:ed|ged)?\b/.ignoresCase()) { match in
            "Single-\(match.1.lowercased())"
        }
    }

    /// "18reps 28reps 38reps", copied from a page that numbers the sets: 8, 8, and 8.
    static func withoutSetNumbers(_ text: String) -> String {
        let glued = /\b(\d)(\d{1,2})reps/
        let numbers = text.matches(of: glued).compactMap { Int($0.1) }
        guard numbers.count > 1, numbers == Array(1 ... numbers.count) else { return text }
        var isFirst = true
        return text.replacing(glued) { match in
            defer { isFirst = false }
            return "\(isFirst ? "" : ", ")\(match.2) reps"
        }
    }

    // MARK: Names

    /// Whether an unknown name with numbers is an exercise's, not a sentence.
    static func couldBeName(_ name: String) -> Bool {
        let words = name.lowercased().split(separator: " ").map(String.init)
        guard (1 ... 10).contains(words.count), let first = words.first else { return false }
        let talk: Set = [
            "if", "you", "your", "i", "we", "it", "this", "that", "these", "when", "once", "after",
            "before", "aim", "add", "increase", "try", "keep", "make", "take", "use", "start",
            "finish", "finally", "want", "sleep", "eat", "drink", "week", "weeks", "goal", "here",
            "here's",
            "great", "hi",
            "there", "do", "perform", "repeat", "stop", "work", "wait", "progress", "warm-up",
            "warmup", "warm", "cooldown", "total", "time", "duration", "deload", "note", "focus",
            "day", "days", "hold", "squeeze", "pause", "lower", "drive", "go", "rest", "min",
            "every",
            "each", "estimated", "then", "on", "in", "as", "level", "light",
        ]
        let verbs: Set = [
            "is",
            "are",
            "you",
            "your",
            "should",
            "will",
            "can",
            "until",
            "i",
            "so",
            "chosen",
        ]
        return !talk.contains(first) && verbs.isDisjoint(with: words)
    }

    /// Whether a line with no numbers is only an exercise's name, not a sentence with it in.
    static func isOnlyName(_ text: String, _ reading: LineReading) -> Bool {
        reading.words.joined(separator: " ").split(separator: " ").count <= 4
            && !(text.last.map { ".!?".contains($0) } ?? false)
    }
}
