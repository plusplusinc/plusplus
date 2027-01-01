import Foundation

/// The name a progression someone made has until they set one. It follows its exercises, so a
/// third joining can change it.
extension ExerciseList {
    /// The words the names of `exercises` share, as the easiest's has them, "Bench press"; else
    /// the muscle group most of them mainly work, "Chest"; else "Progression".
    func name(for exercises: [Exercise]) -> String {
        sharedWords(in: exercises.map(\.name)) ?? sharedGroup(of: exercises) ?? "Progression"
    }

    /// `name`, or the first of "`name` 2", "`name` 3", … that is none of `names`.
    static func untaken(_ name: String, among names: [String]) -> String {
        guard isName(name, among: names) else { return name }
        var number = 2
        while isName("\(name) \(number)", among: names) {
            number += 1
        }
        return "\(name) \(number)"
    }

    /// The longest run of whole words of the first name that all of them hold, by the search's
    /// folding, so "pushup" is "Push-up". Not one of a letter or two, and not one that starts or
    /// ends on a word such as "with", which names nothing.
    private func sharedWords(in names: [String]) -> String? {
        guard let first = names.first else { return nil }
        let others = names.dropFirst().map { Set(Self.runs(in: $0).map(\.folded)) }
        let shared = Self.runs(in: first).filter { run in
            run.folded.count > 2 && !Self.joiners.contains(run.words.first?.lowercased() ?? "")
                && !Self.joiners.contains(run.words.last?.lowercased() ?? "")
                && others.allSatisfy { $0.contains(run.folded) }
        }
        // The first of the longest: `max` keeps the last of equals.
        return shared.reversed().max { $0.folded.count < $1.folded.count }
            .map { Self.createdName(from: $0.words.joined(separator: " ")) }
    }

    /// Every run of whole words in `name`, and it folded.
    private static func runs(in name: String) -> [(words: [Substring], folded: String)] {
        let words = name.split(whereSeparator: \.isWhitespace)
        return words.indices.flatMap { start in
            (start ..< words.endIndex).map { end in
                let run = Array(words[start ... end])
                return (run, FilterOffer.folded(run.joined()))
            }
        }
    }

    private static let joiners: Set = [
        "a", "an", "and", "at", "for", "from", "in", "into", "of", "on", "or", "the", "to", "with",
    ]

    /// The muscle group more than half of them mainly work, the most of them first, then A to Z.
    private func sharedGroup(of exercises: [Exercise]) -> String? {
        let groups = exercises.map(groups(of:))
        let counts = MuscleGroup.alphabetical.map { group in
            (name: group.name, count: groups.count { $0.contains(group) })
        }
        return counts.reversed().max { $0.count < $1.count }
            .flatMap { $0.count * 2 > exercises.count ? $0.name : nil }
    }
}
