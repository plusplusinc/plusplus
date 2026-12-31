/// How hard one good rep of an exercise is (or a normal hold, or a minute), at a sensible starting
/// weight, from 1 to 5: 1, almost anyone can do it; 2, most people can with a little practice; 3
/// takes some training; 4 takes real strength or skill; 5 takes a long time to work up to.
///
/// Every built-in has one (`Exercise.difficulty`), which customizing it leaves; a created
/// exercise has that of the built-in its name holds, or none (`ExerciseList.difficulty(of:)`).
/// The lists filter by a range of them (`ExerciseFilter.difficulty`), and no row shows one.
public enum Difficulty {
    public static let scale = 1 ... 5

    /// A range the Difficulty sheet sets in one tap.
    public struct Shortcut: Hashable, Sendable {
        public let name: String
        public let range: ClosedRange<Int>

        /// It as VoiceOver reads it: "Harder, 3 to 5".
        public var spoken: String {
            "\(name), \(Difficulty.spoken(range))"
        }
    }

    /// The sheet's shortcuts: around the difficulty of the exercise being swapped, easier, the
    /// same, and harder, each only where the scale has some; with none to go by, as in Add
    /// exercise, the scale's own three.
    public static func shortcuts(around current: Int?) -> [Shortcut] {
        guard let current else {
            return [
                Shortcut(name: "Easy", range: 1 ... 2),
                Shortcut(name: "Medium", range: 3 ... 3),
                Shortcut(name: "Hard", range: 4 ... 5),
            ]
        }
        var shortcuts = [Shortcut(name: "Same", range: current ... current)]
        if current > scale.lowerBound {
            shortcuts.insert(
                Shortcut(name: "Easier", range: scale.lowerBound ... current - 1),
                at: 0,
            )
        }
        if current < scale.upperBound {
            shortcuts.append(Shortcut(name: "Harder", range: current + 1 ... scale.upperBound))
        }
        return shortcuts
    }

    /// "3–5", or "3" for one number.
    static func label(_ range: ClosedRange<Int>) -> String {
        words(range, joined: "\u{2013}")
    }

    /// "3 to 5", or "3" for one number.
    static func spoken(_ range: ClosedRange<Int>) -> String {
        words(range, joined: " to ")
    }

    private static func words(_ range: ClosedRange<Int>, joined separator: String) -> String {
        range.count == 1
            ? "\(range.lowerBound)" : "\(range.lowerBound)\(separator)\(range.upperBound)"
    }
}

extension ExerciseFilter {
    public var isDifficultyOn: Bool {
        difficulty != Difficulty.scale
    }

    /// The Difficulty button's words while it is on, its name with them, since a number alone
    /// says nothing: "Difficulty 3–5", "Difficulty 3".
    public var difficultyLabel: String? {
        isDifficultyOn ? "Difficulty \(Difficulty.label(difficulty))" : nil
    }

    /// What VoiceOver reads after the button's name while it is on: "3 to 5", "3".
    public var difficultySpoken: String? {
        isDifficultyOn ? Difficulty.spoken(difficulty) : nil
    }

    /// Whether the two differ in no filter but Difficulty.
    public func isSameButDifficulty(as other: Self) -> Bool {
        var one = self
        one.difficulty = other.difficulty
        return one == other
    }
}

extension ExerciseList {
    /// `exercise`'s difficulty: its own for a built-in, a customized one too; for a created one,
    /// that of the built-in its name holds, 2 for Depth pushup as for Push-up; nil with none.
    public func difficulty(of exercise: Exercise) -> Int? {
        exercise.difficulty ?? namesake(of: exercise)?.difficulty
    }

    func passesDifficulty(_ exercise: Exercise, in filter: ExerciseFilter) -> Bool {
        !filter.isDifficultyOn || difficulty(of: exercise).map(filter.difficulty.contains) ?? false
    }

    /// Those of `exercises` that pass `filter`'s Difficulty, the easiest first and each
    /// difficulty's in their order; all of them, as they are, while it is off.
    func easiestFirst(_ exercises: [Exercise], in filter: ExerciseFilter) -> [Exercise] {
        guard filter.isDifficultyOn else { return exercises }
        let rated = Dictionary(grouping: exercises, by: difficulty(of:))
        return filter.difficulty.flatMap { rated[$0, default: []] }
    }
}
