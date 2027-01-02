/// How hard one good rep of an exercise is (or a normal hold, or a minute), at a sensible starting
/// weight, from 1 to 5: 1, almost anyone can do it; 2, most people can with a little practice; 3
/// takes some training; 4 takes real strength or skill; 5 takes a long time to work up to.
///
/// Every built-in has one (`Exercise.level`), which customizing it leaves; a created exercise has
/// one from its place in a progression or its name, or none (`ExerciseList.level(of:)`).
/// The lists filter by a range of them (`ExerciseFilter.level`), and no row shows one.
public enum Level {
    public static let scale = 1 ... 5
    /// What the sheet's slider reads at the scale's two ends.
    public static let easiest = "Easiest"
    public static let hardest = "Hardest"

    /// A range the Level sheet sets in one tap.
    public struct Shortcut: Hashable, Sendable {
        public let name: String
        public let range: ClosedRange<Int>

        /// It as VoiceOver reads it: "Harder, 3 to 5".
        public var spoken: String {
            "\(name), \(Level.spoken(range))"
        }
    }

    /// The sheet's shortcuts: around the level of the exercise being swapped, easier, the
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
    public var isLevelOn: Bool {
        level != Level.scale
    }

    /// The Level button's words while it is on, its name with them, since a number alone
    /// says nothing: "Level 3–5", "Level 3".
    public var levelLabel: String? {
        isLevelOn ? "Level \(Level.label(level))" : nil
    }

    /// What VoiceOver reads after the button's name while it is on: "3 to 5", "3".
    public var levelSpoken: String? {
        isLevelOn ? Level.spoken(level) : nil
    }

    /// Whether the two differ in no filter but Level.
    public func isSameButLevel(as other: Self) -> Bool {
        var one = self
        one.level = other.level
        return one == other
    }
}

extension ExerciseList {
    /// `exercise`'s level: its own for a built-in, a customized one too; for a created one, its
    /// place's in the progressions it is in (`placedLevel(of:)`), or else that of the built-in
    /// its name holds, 2 for Depth pushup as for Push-up; nil with none.
    public func level(of exercise: Exercise) -> Int? {
        level(of: exercise, among: nil)
    }

    private func level(of exercise: Exercise, among namesakes: [Namesake]?) -> Int? {
        exercise.level ?? placedLevel(of: exercise.id)
            ?? ratedLevel(of: exercise, among: namesakes)
    }

    /// `exercise`'s level wherever it is put: its own, or that of the built-in its name holds.
    func ratedLevel(of exercise: Exercise, among namesakes: [Namesake]?) -> Int? {
        exercise.level ?? namesake(of: exercise, among: namesakes)?.level
    }

    /// The level a created exercise has from where it is put: the nearest built-in's before it,
    /// the highest where it is in several progressions; with none before it in any, the nearest's
    /// after it, the lowest.
    private func placedLevel(of id: Exercise.ID) -> Int? {
        let sides = progressions.compactMap { progression in
            progression.exercises.firstIndex { $0.id == id }.map {
                (
                    before: progression.exercises[..<$0].last { $0.level != nil }?.level,
                    after: progression.exercises[$0...].first { $0.level != nil }?.level,
                )
            }
        }
        return sides.compactMap(\.before).max() ?? sides.compactMap(\.after).min()
    }

    func passesLevel(_ exercise: Exercise, in filter: ExerciseFilter) -> Bool {
        !filter.isLevelOn || level(of: exercise).map(filter.level.contains) ?? false
    }

    /// Those of `exercises` that pass `filter`'s Level, the easiest first and each
    /// level's in their order; all of them, as they are, while it is off. The names one with no
    /// level of its own is looked for in are folded once, and only for such a one: a thumb on
    /// Level's slider asks for the list again at each number.
    func easiestFirst(_ exercises: [Exercise], in filter: ExerciseFilter) -> [Exercise] {
        guard filter.isLevelOn else { return exercises }
        let namesakes = exercises.contains { $0.level == nil } ? namesakes : []
        let rated = Dictionary(grouping: exercises) { level(of: $0, among: namesakes) }
        return filter.level.flatMap { rated[$0, default: []] }
    }
}
