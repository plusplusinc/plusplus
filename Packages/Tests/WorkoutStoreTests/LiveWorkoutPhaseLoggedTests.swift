import Foundation
import Testing
@testable import WorkoutRules

/// How far the screen has drawn a set just logged, in every phase and beat: what each reader
/// says of it.
@Suite("A set just logged, as far as it is drawn")
struct LiveWorkoutPhaseLoggedTests {
    private static let set = PlannedSet(row: UUID(), round: 1, side: nil)
    private static let next = PlannedSet(row: UUID(), round: 1, side: nil)
    private static let step = LiveWorkout.Step.nextExercise(to: next, way: .onward)

    /// The readers that say the set, in one phase.
    struct Readers: OptionSet, Sendable, CustomStringConvertible {
        let rawValue: Int
        /// Drawn without it (`hidden`).
        static let hidden = Self(rawValue: 1)
        /// Hidden by an End now, so what End moves, it moves from where it is drawn.
        static let endHides = Self(rawValue: 2)
        /// Still drawn on its row, its count held (`loggedAndDrawn`).
        static let drawn = Self(rawValue: 4)
        /// The key keeps its words (`keySet`).
        static let key = Self(rawValue: 8)

        var description: String {
            "\(rawValue)"
        }
    }

    private static func moving(_ beat: LiveWorkoutPhase.Move.Beat) -> LiveWorkoutPhase {
        .movingOn(.init(set: set, way: .onward, beat: beat))
    }

    private static func leavingRest(
        _ motion: LiveWorkoutPhase.LeavingRest
            .Motion,
    ) -> LiveWorkoutPhase {
        .leavingRest(.init(set: set, isBack: false, motion: motion))
    }

    private static func resting(
        _ beat: LiveWorkoutPhase.Resting.Beat,
        isWithin: Bool,
    ) -> LiveWorkoutPhase {
        .resting(.init(set: set, isBack: false, isWithinExercise: isWithin, beat: beat))
    }

    private static let table: [(LiveWorkoutPhase, Readers)] = [
        (.idle, []),
        (.starting(.pressed), []),
        (.starting(.growing), []),
        (.starting(.landed), []),
        (.starting(.fadingIn), []),
        (.running, []),
        (.countingIn, []),
        (.loggingEarly(set), [.hidden, .endHides, .drawn]),
        (.held(set), [.hidden, .endHides, .drawn]),
        (
            .marking(.init(set: set, step: step, rests: false, moves: true)),
            [.hidden, .endHides, .drawn, .key],
        ),
        (moving(.logged), [.hidden, .endHides, .drawn, .key]),
        (moving(.shown), [.endHides, .drawn, .key]),
        (moving(.landed), [.endHides, .drawn, .key]),
        (moving(.shifting), [.key]),
        (moving(.rolled), []),
        (leavingRest(.moving(.shown)), [.endHides]),
        (leavingRest(.moving(.landed)), [.endHides]),
        (leavingRest(.moving(.shifting)), []),
        (leavingRest(.moving(.rolled)), []),
        (leavingRest(.fading), []),
        (.closing(set, isShown: false), [.hidden, .endHides, .drawn, .key]),
        (.closing(set, isShown: true), [.drawn, .key]),
        (.fadingOn(set, isShown: false), [.hidden, .endHides, .drawn, .key]),
        (.fadingOn(set, isShown: true), [.drawn, .key]),
    ]

    private static func resting(isWithin: Bool) -> [(LiveWorkoutPhase, Readers)] {
        [
            (resting(.logged, isWithin: isWithin), [.hidden, .endHides, .drawn]),
            (resting(.shown, isWithin: isWithin), []),
            (resting(.landed, isWithin: isWithin), []),
            (resting(.settled, isWithin: isWithin), []),
            (resting(.returning, isWithin: isWithin), []),
        ]
    }

    @Test("Each reader's answer, phase by phase")
    func answers() {
        let workoutSession = WorkoutSession(
            workoutID: UUID(),
            workoutName: "Test",
            startedAt: Date(timeIntervalSinceReferenceDate: 0),
        )
        let rests = Self.resting(isWithin: true) + Self.resting(isWithin: false)
        for (phase, expected) in Self.table + rests {
            var readers: Readers = []
            if phase.hidden == [Self.set] { readers.insert(.hidden) }
            if phase.loggedAndDrawn == Self.set { readers.insert(.drawn) }
            if phase.keySet == Self.set { readers.insert(.key) }
            #expect(phase.endingHidden == nil)
            var ended = phase
            ended.end(workoutSession)
            if ended.endingHidden == Self.set { readers.insert(.endHides) }
            #expect(readers == expected, "\(phase)")
            // Ended, the set it hid stays hidden, and no other reader says it.
            #expect(ended.hidden == (ended.endingHidden.map { [$0] } ?? []) || ended == phase)
            #expect(ended.loggedAndDrawn == nil || ended == phase)
        }
    }
}
