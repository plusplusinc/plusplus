import Foundation

/// Finds the exercise a plan means by a name, and says how sure it is. It never settles for part
/// of a name: "leg press" is no kind of press the app has, so it is a new exercise.
struct ExerciseNames {
    enum Match: Equatable {
        /// The exercise's own name, or another spelling of it.
        case same(Exercise)
        /// The exercise people usually mean by it.
        case likely(Exercise)

        var exercise: Exercise {
            switch self {
            case let .same(exercise), let .likely(exercise): exercise
            }
        }
    }

    private let byKey: [String: Exercise]
    private let byID: [String: Exercise]
    /// Every word of a name or an alias, for a misspelled one to be read as.
    private let vocabulary: Set<String>

    init(_ exercises: [Exercise]) {
        byKey = Dictionary(
            exercises.map { (Self.key($0.name), $0) },
            uniquingKeysWith: { first, _ in first },
        )
        byID = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let keys = Array(byKey.keys) + Self.same.keys + Self.likely.keys
        vocabulary = Set(keys.flatMap { $0.split(separator: " ").map(String.init) })
    }

    func exercise(id: String) -> Exercise? {
        byID[id]
    }

    func match(_ name: String) -> Match? {
        let words = Self.words(name)
        guard !words.isEmpty, words.count <= 8 else { return nil }
        if let match = known(words) {
            return match
        }
        let corrected = words.map(corrected)
        if corrected != words, let match = known(corrected) {
            return .likely(match.exercise)
        }
        return nil
    }

    private func known(_ words: [String]) -> Match? {
        if let match = lookup(words) ?? withoutGear(words) {
            return match
        }
        let plain = words.filter { !Self.manners.contains($0) }
        guard !plain.isEmpty, plain != words else { return nil }
        if let match = lookup(plain) ?? withoutGear(plain) {
            // "Seated row" is a machine, where "row" alone is a bar.
            if case .likely = match, words.contains("seated") { return nil }
            return .likely(match.exercise)
        }
        return nil
    }

    private func lookup(_ words: [String]) -> Match? {
        let key = words.sorted().joined(separator: " ")
        // Its own name says which one, whatever else people mean by it: someone may have made a
        // "Shoulder press".
        if let exercise = byKey[key], !Self.loose.contains(exercise.id) {
            return .same(exercise)
        }
        if let id = Self.likely[key], let exercise = byID[id] {
            return .likely(exercise)
        }
        if let exercise = byKey[key] ?? Self.same[key].flatMap({ byID[$0] }) {
            return .same(exercise)
        }
        return nil
    }

    /// "Dumbbell Romanian deadlift", for one the app does with dumbbells already. Other kit
    /// makes it another exercise.
    private func withoutGear(_ words: [String]) -> Match? {
        let gear = words.compactMap { Self.gear[$0] }
        let plain = words.filter { Self.gear[$0] == nil }
        guard !gear.isEmpty, !plain.isEmpty, let match = lookup(plain) else { return nil }
        return match.exercise.equipment.isSuperset(of: gear) ? match : nil
    }

    // MARK: Spelling

    /// `word`, or the one known word a slip away from it.
    private func corrected(_ word: String) -> String {
        guard word.count >= 4, !vocabulary.contains(word) else { return word }
        let near = vocabulary.filter { isSlip(word, of: $0) }
        return near.count == 1 ? near.first ?? word : word
    }

    /// One letter added, dropped, changed, or swapped with the next; two in a long word. In a
    /// short one a changed letter makes another word: "hack squat" is no back squat.
    private func isSlip(_ word: String, of known: String) -> Bool {
        guard known.count >= 4, abs(word.count - known.count) <= 2 else { return false }
        if word.count == known.count, word.count < 5 { return false }
        return Self.distance(Array(word), Array(known)) <= (known.count >= 8 ? 2 : 1)
    }

    static func distance(_ one: [Character], _ other: [Character]) -> Int {
        var before = [Int]()
        var last = Array(0 ... other.count)
        for (i, first) in one.enumerated() {
            var row = [i + 1]
            for (j, second) in other.enumerated() {
                var best = min(last[j + 1] + 1, row[j] + 1, last[j] + (first == second ? 0 : 1))
                if i > 0, j > 0, first == other[j - 1], one[i - 1] == second {
                    best = min(best, before[j - 1] + 1)
                }
                row.append(best)
            }
            before = last
            last = row
        }
        return last[other.count]
    }

    // MARK: Keys

    /// A name's words in one spelling and any order: "DB Bench-Presses" and "bench press,
    /// dumbbell" are one.
    static func key(_ name: String) -> String {
        words(name).sorted().joined(separator: " ")
    }

    static func words(_ name: String) -> [String] {
        let folded = name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .replacing("'", with: "").replacing("\u{2019}", with: "")
        let plain = folded.split { !$0.isLetter && !$0.isNumber }
            .map { singular(String($0)) }
            .flatMap { (spellings[$0] ?? $0).split(separator: " ").map(String.init) }
        return joined(plain.filter { !["the", "a", "of", "and", "with", "s"].contains($0) })
    }

    private static func singular(_ word: String) -> String {
        guard word.count > 3, word.hasSuffix("s"), !word.hasSuffix("ss"),
              !["triceps", "biceps", "jacks", "abs", "cross", "pres"].contains(word)
        else { return word }
        for ending in ["shes", "ches", "sses"] where word.hasSuffix(ending) {
            return String(word.dropLast(2))
        }
        return String(word.dropLast())
    }

    /// Two words some write as one the other way round: "kettle bell".
    private static func joined(_ words: [String]) -> [String] {
        var result: [String] = []
        for word in words {
            if word == "bell", let last = result.last, ["dumb", "bar", "kettle"].contains(last) {
                result[result.count - 1] = last + word
            } else {
                result.append(word)
            }
        }
        return result
    }

    private static let spellings = [
        "db": "dumbbell", "dbs": "dumbbell", "bb": "barbell", "kb": "kettlebell",
        "bw": "bodyweight", "tricep": "triceps", "tri": "triceps", "bicep": "biceps",
        "bi": "biceps", "ohp": "barbell overhead press", "rdl": "romanian deadlift",
        "bss": "bulgarian split squat", "tgu": "turkish get up", "pushup": "push up",
        "pullup": "pull up", "chinup": "chin up", "pressup": "push up", "situp": "sit up",
        "stepup": "step up", "getup": "get up", "ups": "up", "deadbug": "dead bug",
        "deadhang": "dead hang",
        "flye": "fly", "flie": "fly", "flies": "fly", "ext": "extension", "alt": "alternating",
        "lat": "lateral", "1": "one", "single": "one", "jack": "jacks",
        "mtn": "mountain", "medball": "medicine ball", "med": "medicine",
        "farmer": "farmers", "child": "childs", "world": "worlds",
        "skipping": "jump rope", "sqt": "squat", "sq": "squat", "dl": "deadlift",
        "bp": "bench press", "incl": "incline",
        "benchpress": "bench press", "facepull": "face pull", "stretching": "stretch",
        "glut": "glute", "hammie": "hamstring", "running": "run", "jogging": "jog",
        "cycling": "cycle", "biking": "bike", "rowing": "rower", "walking": "walk",
    ]

    /// Kit that says how an exercise is done, by the word for it.
    static let gear: [String: Equipment] = [
        "dumbbell": .dumbbells, "barbell": .barbell, "kettlebell": .kettlebell, "band": .band,
        "banded": .band, "ring": .rings,
    ]

    /// Ways of doing an exercise that leave it the same one.
    private static let manners: Set<String> = [
        "paused", "pause", "slow", "heavy", "light", "strict", "explosive", "controlled", "flat",
        "standing", "seated", "alternating", "weighted", "conventional", "regular", "standard",
        "warm", "warmup", "back", "off", "backoff", "working", "easy", "steady", "moderate",
        "full", "deep", "basic", "neutral", "grip", "overhand", "wide", "optional",
    ]
}
