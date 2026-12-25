import Foundation

extension LineReading {
    /// Finds the exercise, in the name, the name with the words after it ("Bench press
    /// (barbell)"), or the name up to an "or"; what isn't its name joins the words.
    mutating func settleName(_ names: ExerciseNames, in text: String) -> ExerciseNames.Match? {
        takeGear()
        if let next = words.first, !next.contains(where: \.isNumber),
           let match = names.match("\(name) \(next)")
        {
            name += " \(next)"
            words.removeFirst()
            return match
        }
        if let match = names.match(name) ?? matchEitherGear(names) { return match }
        for word in ["/", " or ", " with ", " superset"] {
            guard let found = name.lowercased().range(of: word) else { continue }
            let first = String(name[..<found.lowerBound])
            if let match = names.match(first) {
                let after = name[found.lowerBound...].trimmingCharacters(in: .whitespaces)
                words.insert(after, at: 0)
                name = first
                return .likely(match.exercise)
            }
        }
        // "Machine chest press or dumbbell bench press" is the first; "doorway or towel row" is
        // one.
        if let or = name.firstRange(of: " or "), name[..<or.lowerBound].contains(" "),
           name[or.upperBound...].contains(" ")
        {
            words.insert(name[or.lowerBound...].trimmingCharacters(in: .whitespaces), at: 0)
            name = String(name[..<or.lowerBound])
        }
        takeVariation(in: text)
        return nil
    }

    /// "Front squat (dumbbell)" and "Chest press, leverage machine" with the kit first, as the
    /// app's own names have it.
    private mutating func takeGear() {
        guard let next = words.first, !name.isEmpty else { return }
        let kit = next.lowercased().split(separator: " ")
        let isKit = !kit.isEmpty && kit.allSatisfy { Self.kit.contains(String($0)) }
        guard isKit, ExerciseNames.words(name).allSatisfy({ ExerciseNames.gear[$0] == nil })
        else { return }
        name = "\(next) \(name)"
        words.removeFirst()
    }

    private static let kit: Set<String> = [
        "dumbbell", "dumbbells", "db", "barbell", "bb", "kettlebell", "kb", "cable", "machine",
        "leverage", "smith", "band", "banded", "ez", "bar", "trap", "plate", "bodyweight",
    ]

    /// "Cable/dumbbell lateral raise", "dumbbell or band row": the kit the app has it with.
    private mutating func matchEitherGear(_ names: ExerciseNames) -> ExerciseNames.Match? {
        let either = /\b([\w-]+)(?:\s*\/\s*|\s+or\s+)([\w-]+)\b/
        guard let found = name.firstMatch(of: either),
              Self.kit.contains(found.1.lowercased()), Self.kit.contains(found.2.lowercased())
        else { return nil }
        for gear in [found.1, found.2] {
            let one = name.replacingCharacters(in: found.range, with: gear)
            if let match = names.match(one) {
                words.insert(name, at: 0)
                return .likely(match.exercise)
            }
        }
        return nil
    }

    /// "Side bend (left side)" and "press (close grip)" are other exercises than without: a name
    /// nothing here knows keeps what says so.
    private mutating func takeVariation(in text: String) {
        guard let next = words.first, text.contains("(\(next))") else { return }
        let said = next.lowercased().split { !$0.isLetter }.map(String.init)
        if said.count <= 3, !Self.variations.isDisjoint(with: said) {
            name += " (\(next.lowercased()))"
            words.removeFirst()
        }
    }

    private static let variations: Set<String> = [
        "grip", "stance", "kneeling", "standing", "seated", "elevated", "incline", "decline",
        "left", "right", "assisted", "weighted", "lying", "supported", "straight", "bent",
    ]
}
