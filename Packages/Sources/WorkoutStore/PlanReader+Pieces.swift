import Foundation

// Supersets, and lines that hold several exercises.

extension PlanWords {
    // MARK: Supersets, rests, and what the app can't do

    /// The heading of exercises done one after the other.
    struct CircuitHeading {
        var name: String?
        var rounds: Int?
        var rest: Int?
    }

    /// Words a circuit's heading has beside "circuit" and its rounds.
    private static let circuitWords = Set("""
    do complete repeat through a b c d the following for main this each all exercises finisher \
    core final strength conditioning first second of time
    """.split(separator: " "))

    static func circuit(_ text: String) -> CircuitHeading? {
        // "5 x 3-min rounds": the rounds, though not their clock.
        if let match = text
            .firstMatch(of: /^(\d+)\s*x\s*\d+[- ]?min\w*\s+rounds?\b/.ignoresCase())
        {
            return CircuitHeading(rounds: Int(match.1))
        }
        // "Beginner sample (5 rounds):".
        if let match = text.firstMatch(of: /^([A-Za-z][^:()]{2,30})\s*\((\d+)\s*rounds?\):?$/) {
            let isName = circuit(String(match.1)) == nil
            let name = isName ? capitalized(String(match.1)) : nil
            return CircuitHeading(name: name, rounds: Int(match.2))
        }
        let text = text.replacing(/^week\s*\d+\s*[,:-]\s*/.ignoresCase(), with: "")
        let lowered = text.lowercased()
        let opens = lowered.contains(#/
            ^(?:(?:\w+\s+)?(?:superset|circuit|tri-?set|giant\x20set)\b(?!\s+with))
        /#)
        let isRounds = lowered.contains(#/
            ^(?:do\s+|complete\s+|repeat\s+)?\d+(?:\s*-\s*\d+)?\s*(?:rounds?|times)(?:\s+through)?\b
        /#)
        guard opens || isRounds else { return nil }
        // With an exercise after it, it is a line of them: "Superset: curls 3x12 / dips 3x10".
        let reading = LineReading(text)
        var name = ([reading.name] + reading.words).joined(separator: " ").lowercased()
        for word in ["superset", "circuit", "tri-set", "triset", "giant set", "rounds", "round"] {
            name = name.replacing(word, with: " ")
        }
        let others = name.split(separator: " ").filter { !circuitWords.contains($0) }
        guard others.isEmpty, reading.weights.isEmpty else { return nil }
        let rounds = lowered.firstMatch(of: #/
            (\d+)(?:\s*-\s*\d+)?\s*(?:rounds?|sets|times)|x\s*(\d+)
        /#)
        let count = (rounds?.1 ?? rounds?.2).flatMap { Int($0) }
        return CircuitHeading(rounds: count, rest: reading.rest)
    }

    struct InlineCircuit {
        let heading: String
        let exercises: [String]
        /// The sentence after them, such as their rest.
        let after: String
    }

    /// "4 rounds of 10 push-ups, 20 squats and a 30 second plank", all in one line.
    static func inlineCircuit(_ text: String)
        -> InlineCircuit?
    {
        let whole = #/
            ^((?:do\s+|complete\s+)?\d+\s*(?:rounds?|sets?|times)(?:\s+(?:through|
            of))*)\s*[:-]?\s+([^.]*[,+][^.]*)(?:\.\s*(.*))?$
        /#
        guard let match = text.firstMatch(of: whole.ignoresCase()) else { return nil }
        let items = split(String(match.2), /\s+\+\s+|\s*,\s*(?:and\s+)?(?:then\s+)?|\s+and\s+/)
            .map { $0.replacing(/^(?:an?|and)\s+/.ignoresCase(), with: "") }
        guard items.count > 1, items.allSatisfy({ item in
            let reading = LineReading(item)
            return reading.hasNumbers && couldBeName(reading.name)
        }) else { return nil }
        return InlineCircuit(
            heading: String(match.1),
            exercises: items,
            after: match.3.map(String.init) ?? "",
        )
    }

    static func isUnsupported(_ text: String) -> Bool {
        guard !text.contains(/^\d+\s*rounds?\s+for\s+time\b/.ignoresCase()) else { return false }
        return text.contains(#/
            \b(?:emom|e2mom|tabata|for\x20time|every\x20minute\x20on\x20the\x20minute)\b|
            \d+[\x20-]?min\w*\s+amrap\b|
            ^amrap\b
            (?!\s+(?!in|for|of|the|as|to|with)[a-z])
        /#.ignoresCase())
    }

    static func isOnlyRest(_ name: String) -> Bool {
        let words = ExerciseNames.words(name)
        let allowed: Set = [
            "between", "set", "round", "all", "exercise", "each", "every", "for", "take", "about",
            "after", "everything", "in", "superset", "then", "rest", "repeat", "period",
        ]
        return words.allSatisfy(allowed.contains)
    }

    /// The line after the muscle or the part of a workout it names first, "Chest: push-ups",
    /// "Finisher: 3 x 20 swings", where what follows is an exercise.
    static func withoutLabel(_ text: String, _ names: ExerciseNames) -> String? {
        let label = #/
            ^(?:upper\x20body|lower\x20body|legs?|chest|back|shoulders?|delts|biceps|triceps|arms|
            quad(?:s|riceps)|hamstrings?|glutes?|calves|abs|core|warm[\x20-]?up|cool[\x20-]?down|
            finisher|cardio|main\x20lifts?|accessory|
            strength)(?:\s*\([^)]*\))?\s*:\s*(?=[A-Za-z0-9])
        /#
        guard let match = text.prefixMatch(of: label.ignoresCase()) else { return nil }
        let after = String(text[match.range.upperBound...])
        let reading = LineReading(after)
        guard names.match(reading.name) != nil || couldBeName(reading.name),
              !reading.name.isEmpty
        else { return nil }
        return after
    }

    // MARK: Exercises in a line

    /// The exercises of a line: "Bench 3x5, squat 3x5", "A 3x10 + B 3x10", "Mon: Squat 3x5".
    static func pieces(of line: String) -> [Piece] {
        var text = line
        var group: String?
        if let match = text.prefixMatch(of: #/
            \(?([A-Ha-h])\s?-?\d\s*[.):-]?\s+(?=\S)|(\d)[A-Da-d]\s*(?:[.):-]\s*|\s)(?=\S)
        /#) {
            group = (match.1 ?? match.2).map { $0.uppercased() }
            text = String(text[match.range.upperBound...])
        } else if let match = text.prefixMatch(of: /[A-H]\s*[.):]\s+(?=\S)/) {
            text = String(text[match.range.upperBound...])
        }
        if let match = text.prefixMatch(of: #/
            (?:set|s)\s*\#?\d{1,2}\s*[:.)-]\s*(?=\S)
        /#.ignoresCase()) {
            return [Piece(text: String(text[match.range.upperBound...]), isSet: true)]
        }
        if let match = text.prefixMatch(
            of: #/
                (?:min(?:ute)?|station|exercise|movement|move|round|kettlebell|dumbbell|
                barbell)\s*\d+\s*[:.)-]\s*
            /#
            .ignoresCase(),
        ) {
            text = String(text[match.range.upperBound...])
        }
        var joins = false
        if let match = text.prefixMatch(of: /\+\s*(?=[A-Za-z])/) {
            joins = true
            text = String(text[match.range.upperBound...])
        }
        // "Curls / triceps extensions 3x12".
        var isSuperset = text.contains(/[a-z]\s+\/\s+[A-Za-z]/)
        var isGuess = isSuperset
        if let match = text.prefixMatch(of: #/
            (?:super|tri|giant\x20)-?set\s*\w?\s*:\s*
        /#.ignoresCase()) {
            isSuperset = true
            isGuess = false
            text = String(text[match.range.upperBound...])
        }
        let parts = joined(text, isSuperset: isSuperset) ?? several(text)
        guard let parts else { return [Piece(text: text, group: group, joins: joins)] }
        return parts.enumerated().map { index, part in
            Piece(
                text: part.text,
                group: group,
                joins: index == 0 ? joins : part.joins,
                isGuessedTogether: isGuess && part.joins,
            )
        }
    }

    /// Two or more done together, each with its own name.
    static func joined(_ text: String, isSuperset: Bool) -> [Piece]? {
        let sign = #/
            \s+\+\s+(?=[A-Za-z])|\s*,?\s*\(?\b(?:super-?set(?:ted)?|ss)\s*(?:with|w/|
            w)?\s+(?=[A-Za-z])
        /#
        var parts = split(text, sign)
        if parts.count < 2, isSuperset {
            parts = split(text, /\s+\/\s+|\s+(?:and|&|with)\s+|\s*,\s+(?=[A-Za-z])/)
        }
        guard parts.count > 1, parts.allSatisfy(hasName) else { return nil }
        let readings = parts.map { LineReading($0) }
        guard readings.contains(where: \.hasNumbers) else { return nil }
        // "Curls + dips 3x12": the numbers are both's.
        if let last = readings.last, last.hasScheme,
           readings.dropLast().allSatisfy({ !$0.hasNumbers }),
           let shared = parts.last?.dropFirst(last.name.count)
        {
            parts = parts.enumerated().map { $0 == parts.count - 1 ? $1 : "\($1) \(shared)" }
        }
        return parts.enumerated().map { Piece(text: $1, joins: $0 > 0) }
    }

    /// Several exercises in a row, not joined: every part has a name and its sets.
    static func several(_ text: String) -> [Piece]? {
        let parts = split(text, /\s*[,;]\s+(?:and\s+|then\s+)?(?=[A-Za-z])/)
        guard parts.count > 1, parts.allSatisfy({ part in
            let reading = LineReading(part)
            return reading.hasScheme && couldBeName(reading.name)
        }) else { return nil }
        return parts.map { Piece(text: $0) }
    }

    static func split(_ text: String, _ sign: Regex<Substring>) -> [String] {
        text.split(separator: sign.ignoresCase().wordBoundaryKind(.simple))
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    static func hasName(_ text: String) -> Bool {
        let name = LineReading(text).name
        return name.count > 1 && !name.lowercased().hasPrefix("rest")
    }
}
