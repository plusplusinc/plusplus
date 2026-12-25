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

    private static let numbers = [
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
        let word = /\b(forty-five|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|fifteen|twenty|thirty|forty|sixty|ninety)\b(?![\s-]*(?:arm|leg|hand|side|dumbbell|db|foot))/
        text = text.replacing(word.ignoresCase().wordBoundaryKind(.simple)) { match in
            numbers[match.1.lowercased()].map(String.init) ?? String(match.0)
        }
        let label = /(\d\s*)?\b(sets?|reps?|rounds?)\s*[:=]\s*(\d+(?:\s*(?:-|to)\s*\d+)?)(?!\s*(?:sets?|reps?|x)\b|\d)/
        text = text.replacing(label.ignoresCase().wordBoundaryKind(.simple)) { match in
            match.1 == nil ? "\(match.3) \(match.2)" : String(match.0)
        }
        // "30-second plank".
        text = text.replacing(/(\d)-(?=(?:sec|second|min|minute|rep|lb|pound|kg|mile|meter)s?\b)/, with: { "\($0.1) " })
        let load = /\b(?:weight|load)\s*[:=]\s*(?=\d)/
        text = text.replacing(load.ignoresCase().wordBoundaryKind(.simple), with: "@ ")
        return text.replacing(/\b(?:1|one)[ -](arm|leg)(?:ed)?\b/.ignoresCase()) { match in
            "Single-\(match.1.lowercased())"
        }
    }

    /// "18reps 28reps 38reps", copied from a page that numbers the sets: 8, 8, and 8.
    private static func withoutSetNumbers(_ text: String) -> String {
        let glued = /\b(\d)(\d{1,2})reps/
        let numbers = text.matches(of: glued).compactMap { Int($0.1) }
        guard numbers.count > 1, numbers == Array(1 ... numbers.count) else { return text }
        var isFirst = true
        return text.replacing(glued) { match in
            defer { isFirst = false }
            return "\(isFirst ? "" : ", ")\(match.2) reps"
        }
    }

    // MARK: Headings

    private static let days = [
        "mon": "Monday", "tue": "Tuesday", "wed": "Wednesday", "thu": "Thursday",
        "fri": "Friday", "sat": "Saturday", "sun": "Sunday",
    ]

    static func heading(
        _ text: String,
        _ line: PlanLine,
        _ reading: LineReading,
        _ names: ExerciseNames,
    ) -> Heading? {
        let timeless = text.replacing(/\s*\([^)]*\d\s*min[^)]*\)/.ignoresCase(), with: "")
        let reading = timeless == text ? reading : LineReading(timeless)
        let bare = timeless.trimmingCharacters(in: [" ", ":", "-", "."])
        let lowered = bare.lowercased()
        if lowered.contains(/^(?:.{0,20}\b)?(?:rest|off|recovery)(?: day)?$/),
           lowered.contains(/day|^(?:mon|tue|wed|thu|fri|sat|sun)/)
        {
            return .restDay
        }
        if isDate(lowered) || isCount(lowered) { return .date }
        if let match = bare.firstMatch(of: /^(?:workout|session|routine)\s*:\s*(.+)$/.ignoresCase()),
           !LineReading(String(match.1)).hasNumbers
        {
            return .workout(capitalized(String(match.1)))
        }
        if let name = named(bare, reading) { return .workout(name) }
        guard !reading.hasNumbers else { return nil }
        if isTalkHeading(lowered) { return .talk }
        if isSection(lowered) { return .section }
        if isArea(lowered) { return .workout(capitalized(bare)) }
        let isName = names.match(reading.name) != nil
        guard !isName, !bare.isEmpty, bare.count <= 50 else { return nil }
        if line.isHeading {
            // A bold name alone with its numbers under it is an exercise; one with "#" is not.
            return line.original.hasPrefix("#") ? .workout(capitalized(bare)) : nil
        }
        // A greeting ends in a comma, a sentence in a stop.
        let isShort = bare.split(separator: " ").count <= 4
        if line.startsBlock, isShort, !line.isBulleted, let end = text.last, !",.!?".contains(end),
           reading.words.isEmpty
        {
            return line.number == 1 || text.hasSuffix(":") ? .workout(capitalized(bare)) : nil
        }
        return nil
    }

    /// "Day 1: Push", "Workout A - Lower body", "Monday", "Week 1 Day 2".
    private static func named(_ text: String, _ reading: LineReading) -> String? {
        let day = /^(?:week\s*\d+\s*[,:-]?\s*)?(?:(?:day|workout|session)\s*(?:\d{1,2}|[a-g])\b|(mon|tue|wed|thu|fri|sat|sun)(?:s|nes|rs|ur)?(?:day)?s?\b)\s*(.*)$/
        guard let match = text.firstMatch(of: day.ignoresCase()) else {
            // "Here's what I want you to do on Thursday:"
            if text.count > 20, text.count < 90,
               let last = text.lowercased().split(separator: " ").last,
               last.hasSuffix("day"), let name = days[String(last.prefix(3))]
            {
                return name
            }
            return nil
        }
        var after = String(match.2).trimmingCharacters(in: [" ", ":", "-", ",", ".", "(", ")", "|"])
        let whole = match.1.flatMap { days[$0.lowercased()] } ?? text
        if after.isEmpty { return capitalized(whole) }
        if LineReading(after).hasNumbers { return nil }
        after = capitalized(after)
        return after.count <= 40 ? after : whole
    }

    /// "Tuesday, December 1, 2026 at 6:02 PM", "12/1/26", "2026-12-01".
    private static func isDate(_ text: String) -> Bool {
        text.contains(/^(?:[a-z]+day,?\s+)?(?:(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.?\s+\d{1,2}\b(?!\s*x)|\d{1,2}\s+(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*|\d{4}-\d\d-\d\d|\d{1,2}\/\d{1,2}\/\d{2,4})/)
    }

    /// "Est. 68 min", "11 exercises": what an app's page says of a workout.
    private static func isCount(_ text: String) -> Bool {
        text.contains(/^(?:est|estimated|duration|total time|time|length)\b[^a-z]*(?:\w+[^a-z]*)?\d+\s*(?:-\s*\d+\s*)?min\w*$|^\d+\s*(?:exercises|movements)$/)
    }

    /// "Mon: Squat 3x5, Bench 3x5" as its day and the rest.
    static func dayAndExercises(_ text: String) -> (day: String, rest: String)? {
        let day = /^(mon|tue|wed|thu|fri|sat|sun)(?:s|nes|rs|ur)?(?:day)?s?\b\s*[:-]?\s*(.*)$/
        guard !isDate(text.lowercased()), let match = text.firstMatch(of: day.ignoresCase()),
              LineReading(String(match.2)).hasScheme, let name = days[match.1.lowercased()]
        else { return nil }
        return (name, String(match.2))
    }

    private static func isTalkHeading(_ text: String) -> Bool {
        text.contains(/^(?:(?:general|key|quick|training|important|coaching|form|extra|progress\w*)\s+)?(?:tips?|notes?|progression|guidelines?|how to progress|rules?|reminders?|nutrition|recovery|why this works|instructions|overview|schedule|equipment(?: needed)?|goals?|cues|disclaimer)\b.{0,25}$/)
    }

    private static func isSection(_ text: String) -> Bool {
        text.contains(/^(?:(?:the|a|general|dynamic|quick|optional)\s+)?(?:warm[ -]?ups?|cool[ -]?downs?|main(?: \w+)?|primary(?: \w+)?|secondary(?: \w+)?|accessor(?:y|ies)(?: \w+)?|assistance(?: \w+)?|finishers?|strength(?: \w+)?|isolation(?: \w+)?|compounds?(?: \w+)?|exercises?|workout|the workout|mobility work|stretch(?:es|ing)|conditioning|block \w+|part \w+)(?:\s*\(.*\))?$/)
    }

    /// "Push", "Leg day", "Upper body A", "Full body".
    private static func isArea(_ text: String) -> Bool {
        text.contains(/^(?:heavy |light )?(?:push|pull|legs?|upper|lower|full[ -]?body|total[ -]?body|core|arms?|chest|back|shoulders?|glutes?|abs|cardio)(?:(?:\s*(?:and|&|\/|,|\+)\s*)?\s*(?:body|day|workout|focus|biceps|triceps|chest|back|arms|shoulders|core|abs|legs|glutes|push|pull|\b[a-d]\b|\d))*(?:,?\s*\d+ min\w*)?$/)
            // The commas here are the "Full body, rest 90 sec" kind.
            || text.contains(/^(?:full|upper|lower)[ -]?body(?:,.*rest.*)$/)
    }

    static func capitalized(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: [" ", ":", "-", ",", "."])
        let named = trimmed.replacing(/,?\s*rest\b.*$/.ignoresCase(), with: "")
        return ExerciseList.createdName(from: named)
    }

    // MARK: Supersets, rests, and what the app can't do

    static func circuit(_ text: String) -> (name: String?, rounds: Int?, rest: Int?)? {
        // "Beginner sample (5 rounds):".
        if let match = text.firstMatch(of: /^([A-Za-z][^:()]{2,30})\s*\((\d+)\s*rounds?\):?$/) {
            let isName = circuit(String(match.1)) == nil
            return (isName ? capitalized(String(match.1)) : nil, Int(match.2), nil)
        }
        let text = text.replacing(/^week\s*\d+\s*[,:-]\s*/.ignoresCase(), with: "")
        let lowered = text.lowercased()
        let opens = lowered.contains(/^(?:(?:\w+\s+)?(?:superset|circuit|tri-?set|giant set)\b(?!\s+with))/)
        let isRounds = lowered.contains(/^(?:do\s+|complete\s+|repeat\s+)?\d+(?:\s*-\s*\d+)?\s*(?:rounds?|times)(?:\s+through)?\b/)
        guard opens || isRounds else { return nil }
        // With an exercise after it, it is a line of them: "Superset: curls 3x12 / dips 3x10".
        let reading = LineReading(text)
        var name = ([reading.name] + reading.words).joined(separator: " ").lowercased()
        for word in ["superset", "circuit", "tri-set", "triset", "giant set", "rounds", "round"] {
            name = name.replacing(word, with: " ")
        }
        let others = name.split(separator: " ").filter {
            !["do", "complete", "repeat", "through", "a", "b", "c", "d", "the", "following", "for",
              "main", "this", "each", "all", "exercises", "finisher", "core", "final", "strength",
              "conditioning", "first", "second"].contains($0)
        }
        guard others.isEmpty, reading.weights.isEmpty else { return nil }
        let rounds = lowered.firstMatch(of: /(\d+)(?:\s*-\s*\d+)?\s*(?:rounds?|sets|times)|x\s*(\d+)/)
        return (nil, (rounds?.1 ?? rounds?.2).flatMap { Int($0) }, reading.rest)
    }

    /// "4 rounds of 10 push-ups, 20 squats and a 30 second plank", all in one line.
    static func inlineCircuit(_ text: String) -> (heading: String, exercises: [String], after: String)? {
        let whole = /^((?:do\s+|complete\s+)?\d+\s*(?:rounds?|sets?|times)(?:\s+(?:through|of))*)\s*:?\s+([^.]*,[^.]*)(?:\.\s*(.*))?$/
        guard let match = text.firstMatch(of: whole.ignoresCase()) else { return nil }
        let items = split(String(match.2), /\s*,\s*(?:and\s+)?(?:then\s+)?|\s+and\s+/)
            .map { $0.replacing(/^(?:an?|and)\s+/.ignoresCase(), with: "") }
        guard items.count > 1, items.allSatisfy({ item in
            let reading = LineReading(item)
            return reading.hasNumbers && couldBeName(reading.name)
        }) else { return nil }
        return (String(match.1), items, match.3.map(String.init) ?? "")
    }

    static func isUnsupported(_ text: String) -> Bool {
        text.contains(/\b(?:emom|e2mom|tabata|for time|every minute on the minute)\b|^(?:\d+[ -]?min\w*\s+)?amrap\b/
            .ignoresCase())
    }

    static func isOnlyRest(_ name: String) -> Bool {
        let words = ExerciseNames.words(name)
        let allowed: Set<String> = [
            "between", "set", "round", "all", "exercise", "each", "every", "for", "take", "about",
            "after", "everything", "in", "superset", "then", "rest", "repeat", "period",
        ]
        return words.allSatisfy(allowed.contains)
    }

    /// The line after the muscle or the part of a workout it names first, "Chest: push-ups",
    /// "Finisher: 3 x 20 swings", where what follows is an exercise.
    static func withoutLabel(_ text: String, _ names: ExerciseNames) -> String? {
        let label = /^(?:upper body|lower body|legs?|chest|back|shoulders?|delts|biceps|triceps|arms|quad(?:s|riceps)|hamstrings?|glutes?|calves|abs|core|warm[ -]?up|cool[ -]?down|finisher|cardio|main lifts?|accessory|strength)(?:\s*\([^)]*\))?\s*:\s*(?=[A-Za-z0-9])/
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
        if let match = text.prefixMatch(of: /\(?([A-Ha-h])\s?-?\d\s*[.):-]?\s+(?=\S)|(\d)[A-Da-d]\s*(?:[.):-]\s*|\s)(?=\S)/) {
            group = (match.1 ?? match.2).map { $0.uppercased() }
            text = String(text[match.range.upperBound...])
        } else if let match = text.prefixMatch(of: /[A-H]\s*[.):]\s+(?=\S)/) {
            text = String(text[match.range.upperBound...])
        }
        if let match = text.prefixMatch(of: /(?:set|s)\s*#?\d{1,2}\s*[:.)-]\s*(?=\S)/.ignoresCase()) {
            return [Piece(text: String(text[match.range.upperBound...]), isSet: true)]
        }
        if let match = text.prefixMatch(of: /(?:min(?:ute)?|station|exercise|movement|round)\s*\d+\s*[:.)-]\s*/
            .ignoresCase())
        {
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
        if let match = text.prefixMatch(of: /(?:super|tri|giant )-?set\s*\w?\s*:\s*/.ignoresCase()) {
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
    private static func joined(_ text: String, isSuperset: Bool) -> [Piece]? {
        let sign = /\s+\+\s+(?=[A-Za-z])|\s*,?\s*\(?\b(?:super-?set(?:ted)?|ss)\s*(?:with|w\/|w)?\s+(?=[A-Za-z])/
        var parts = split(text, sign)
        if parts.count < 2, isSuperset {
            parts = split(text, /\s+\/\s+|\s+(?:and|&|with)\s+|\s*,\s+(?=[A-Za-z])/)
        }
        guard parts.count > 1, parts.allSatisfy(hasName) else { return nil }
        let readings = parts.map { LineReading($0) }
        guard readings.contains(where: \.hasNumbers) else { return nil }
        // "Curls + dips 3x12": the numbers are both's.
        if let last = readings.last, last.hasScheme, readings.dropLast().allSatisfy({ !$0.hasNumbers }),
           let shared = parts.last?.dropFirst(last.name.count)
        {
            parts = parts.enumerated().map { $0 == parts.count - 1 ? $1 : "\($1) \(shared)" }
        }
        return parts.enumerated().map { Piece(text: $1, joins: $0 > 0) }
    }

    /// Several exercises in a row, not joined: every part has a name and its sets.
    private static func several(_ text: String) -> [Piece]? {
        let parts = split(text, /\s*[,;]\s+(?:and\s+|then\s+)?(?=[A-Za-z])/)
        guard parts.count > 1, parts.allSatisfy({ part in
            let reading = LineReading(part)
            return reading.hasScheme && couldBeName(reading.name)
        }) else { return nil }
        return parts.map { Piece(text: $0) }
    }

    private static func split(_ text: String, _ sign: Regex<Substring>) -> [String] {
        text.split(separator: sign.ignoresCase().wordBoundaryKind(.simple))
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    private static func hasName(_ text: String) -> Bool {
        let name = LineReading(text).name
        return name.count > 1 && !name.lowercased().hasPrefix("rest")
    }

    // MARK: Names

    /// Whether an unknown name with numbers is an exercise's, not a sentence.
    static func couldBeName(_ name: String) -> Bool {
        let words = name.lowercased().split(separator: " ").map(String.init)
        guard (1 ... 7).contains(words.count), let first = words.first else { return false }
        let talk: Set<String> = [
            "if", "you", "your", "i", "we", "it", "this", "that", "these", "when", "once", "after",
            "before", "aim", "add", "increase", "try", "keep", "make", "take", "use", "start",
            "sleep", "eat", "drink", "week", "weeks", "goal", "here", "here's", "great", "hi",
            "there", "do", "perform", "repeat", "stop", "work", "wait", "progress", "warm-up",
            "warmup", "warm", "cooldown", "total", "time", "duration", "deload", "note", "focus",
            "day", "days", "hold", "squeeze", "pause", "lower", "drive", "go", "rest", "min", "every", "each", "estimated", "then", "on", "in", "as", "level", "light",
        ]
        let verbs: Set<String> = ["is", "are", "you", "your", "should", "will", "can", "until", "i", "so", "chosen"]
        return !talk.contains(first) && verbs.isDisjoint(with: words)
    }

    /// Whether a line with no numbers is only an exercise's name, not a sentence with it in.
    static func isOnlyName(_ text: String, _ reading: LineReading) -> Bool {
        reading.words.joined(separator: " ").split(separator: " ").count <= 4
            && !(text.last.map { ".!?".contains($0) } ?? false)
    }
}
