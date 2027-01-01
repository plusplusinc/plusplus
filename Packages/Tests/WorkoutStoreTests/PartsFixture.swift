import Foundation
import Testing
@testable import WorkoutRules

/// Workouts whose exercises were swapped partway, each reached by the taps that make it, and how
/// each reads as done today.
struct PartsFixture: CustomTestStringConvertible, Sendable {
    /// One tap, 100 s after the last. Rows are the workout's own, from 0.
    enum Tap {
        case log
        /// A set out of its turn.
        case logAt(Int, Int)
        case swap(Int, String)
        case unlog(Int, Int)
        case jump(Int)
        case sets(Int, Int)
    }

    /// The workout: Plank has 3 sets, last, where it is there.
    enum Plan {
        /// Push-up and Pull-up in a superset of 3 rounds, then Plank.
        case superset
        /// Push-up alone with 3 sets, then Plank.
        case lone
        /// Push-up, Pull-up, and Squat in a superset of 3 rounds.
        case three
        /// Push-up with 3 sets and Pull-up with 1 in a superset, as only a stored count makes.
        case unequal
        /// Bulgarian split squat, a side at a time, with 3 sets, then Plank.
        case sides
    }

    /// What was done, in words.
    let name: String
    let plan: Plan
    let taps: [Tap]
    /// Each part with its sets done and planned, a superset's joined by "+".
    let reads: String

    var testDescription: String {
        name
    }

    static let firstOfSuperset = Self(
        name: "A superset's first exercise after round 1",
        plan: .superset,
        taps: [.log, .log, .swap(0, "Incline push-up")],
        reads: "Push-up 1/1 + Pull-up 1/1, Incline push-up 0/2 + Pull-up 0/2, Plank 0/3",
    )

    static let secondOfSuperset = Self(
        name: "A superset's second exercise, with the first's round 2 done",
        plan: .superset,
        taps: [.log, .log, .log, .swap(1, "Chin-up")],
        reads: "Push-up 1/1 + Pull-up 1/1, Push-up 1/2 + Chin-up 0/2, Plank 0/3",
    )

    static let alone = Self(
        name: "An exercise alone after its first set",
        plan: .lone,
        taps: [.log, .swap(0, "Incline push-up")],
        reads: "Push-up 1/1, Incline push-up 0/2, Plank 0/3",
    )

    static let swappedBack = Self(
        name: "Swapped back after a set as the other",
        plan: .lone,
        taps: [.log, .swap(0, "Incline push-up"), .log, .swap(0, "Push-up")],
        reads: "Push-up 1/1, Incline push-up 1/1, Push-up 0/1, Plank 0/3",
    )

    static let earlierUnlogged = Self(
        name: "An earlier set un-logged",
        plan: .lone,
        taps: [.log, .log, .swap(0, "Incline push-up"), .unlog(0, 1)],
        reads: "Incline push-up 0/1, Push-up 1/1, Incline push-up 0/1, Plank 0/3",
    )

    static let earlierUnloggedLastDone = Self(
        name: "An earlier set un-logged, the last done",
        plan: .lone,
        taps: [.log, .log, .swap(0, "Incline push-up"), .log, .unlog(0, 1)],
        reads: "Incline push-up 0/1, Push-up 1/1, Incline push-up 1/1, Plank 0/3",
    )

    static let swappedAgainBeforeOneDone = Self(
        name: "An earlier set un-logged, then swapped again",
        plan: .lone,
        taps: [
            .log, .swap(0, "Incline push-up"), .log, .log, .unlog(0, 2),
            .swap(0, "Decline push-up"),
        ],
        reads: "Push-up 1/1, Decline push-up 0/1, Incline push-up 1/1, Plank 0/3",
    )

    static let partnerAheadSwapped = Self(
        name: "A partner's last set done ahead, then the partner swapped",
        plan: .superset,
        taps: [.log, .log, .logAt(1, 3), .swap(1, "Chin-up")],
        reads: "Push-up 1/1 + Pull-up 1/1, Push-up 0/1 + Chin-up 0/1, "
            + "Push-up 0/1 + Pull-up 1/1, Plank 0/3",
    )

    static let away = Self(
        name: "Away at another exercise",
        plan: .superset,
        taps: [.log, .log, .swap(0, "Incline push-up"), .jump(2)],
        reads: "Push-up 1/1 + Pull-up 1/1, Incline push-up 0/2 + Pull-up 0/2, Plank 0/3",
    )

    static let swappedBackInSuperset = Self(
        name: "Swapped back after a round as the other, in a superset",
        plan: .superset,
        taps: [.log, .log, .swap(0, "Incline push-up"), .log, .log, .swap(0, "Push-up")],
        reads: "Push-up 1/1 + Pull-up 1/1, Incline push-up 1/1 + Pull-up 1/1, "
            + "Push-up 0/1 + Pull-up 0/1, Plank 0/3",
    )

    static let swapped = [
        firstOfSuperset, secondOfSuperset, alone, swappedBack, swappedBackInSuperset,
        earlierUnlogged, earlierUnloggedLastDone, swappedAgainBeforeOneDone,
        partnerAheadSwapped, away,
        Self(
            name: "Having done a round its partner hasn't",
            plan: .superset,
            taps: [.log, .log, .log, .swap(0, "Incline push-up")],
            reads: "Push-up 2/2 + Pull-up 1/2, Incline push-up 0/1 + Pull-up 0/1, Plank 0/3",
        ),
        Self(
            name: "Swapped twice",
            plan: .lone,
            taps: [.log, .swap(0, "Incline push-up"), .log, .swap(0, "Decline push-up")],
            reads: "Push-up 1/1, Incline push-up 1/1, Decline push-up 0/1, Plank 0/3",
        ),
        Self(
            name: "Both of a superset, after different rounds",
            plan: .superset,
            taps: [.log, .log, .swap(0, "Incline push-up"), .log, .log, .swap(1, "Chin-up")],
            reads: "Push-up 1/1 + Pull-up 1/1, Incline push-up 1/1 + Pull-up 1/1, "
                + "Incline push-up 0/1 + Chin-up 0/1, Plank 0/3",
        ),
        Self(
            name: "One of a superset of three",
            plan: .three,
            taps: [.log, .log, .log, .swap(1, "Chin-up")],
            reads: "Push-up 1/1 + Pull-up 1/1 + Goblet squat 1/1, "
                + "Push-up 0/2 + Chin-up 0/2 + Goblet squat 0/2",
        ),
        Self(
            name: "With its partner's sets run out",
            plan: .unequal,
            taps: [.log, .log, .log, .swap(0, "Incline push-up")],
            reads: "Push-up 2/2 + Pull-up 1/1, Incline push-up 0/1, Plank 0/3",
        ),
        Self(
            name: "A set done ahead of its turn",
            plan: .lone,
            taps: [.log, .logAt(0, 3), .swap(0, "Incline push-up")],
            reads: "Push-up 1/1, Incline push-up 0/1, Push-up 1/1, Plank 0/3",
        ),
        Self(
            name: "With a set added",
            plan: .lone,
            taps: [.log, .swap(0, "Incline push-up"), .sets(0, 4)],
            reads: "Push-up 1/1, Incline push-up 0/3, Plank 0/3",
        ),
        Self(
            name: "With its sets lowered under those done",
            plan: .lone,
            taps: [.log, .swap(0, "Incline push-up"), .log, .log, .sets(0, 2)],
            reads: "Push-up 1/1, Incline push-up 1/1, Plank 0/3",
        ),
        Self(
            name: "Jumped to its partner, which then goes first",
            plan: .superset,
            taps: [.log, .log, .swap(0, "Incline push-up"), .jump(1)],
            reads: "Push-up 1/1 + Pull-up 1/1, Incline push-up 0/2 + Pull-up 0/2, Plank 0/3",
        ),
        Self(
            name: "Done a side at a time",
            plan: .sides,
            taps: [.log, .log, .swap(0, "Dumbbell row"), .log],
            reads: "Bulgarian split squat 1/1, Dumbbell row 0/2, Plank 0/3",
        ),
        Self(
            name: "Every set done as the other",
            plan: .lone,
            taps: [.log, .log, .log, .swap(0, "Incline push-up")],
            reads: "Push-up 3/3, Plank 0/3",
        ),
    ]

    static let whole = [
        Self(
            name: "Never swapped",
            plan: .superset,
            taps: [.log, .log, .log],
            reads: "Push-up 2/3 + Pull-up 1/3, Plank 0/3",
        ),
        Self(
            name: "Swapped with nothing done",
            plan: .superset,
            taps: [.swap(0, "Incline push-up")],
            reads: "Incline push-up 0/3 + Pull-up 0/3, Plank 0/3",
        ),
        Self(
            name: "Swapped back with none done as the other",
            plan: .superset,
            taps: [.log, .log, .swap(0, "Incline push-up"), .swap(0, "Push-up")],
            reads: "Push-up 1/3 + Pull-up 1/3, Plank 0/3",
        ),
        Self(
            name: "Its only set un-logged",
            plan: .lone,
            taps: [.log, .swap(0, "Incline push-up"), .unlog(0, 1)],
            reads: "Incline push-up 0/3, Plank 0/3",
        ),
    ]

    /// The workout after each tap, the one with none first.
    func steps() throws -> [LiveWorkout] {
        var steps = try [JumpFixture.live(workout())]
        for (index, tap) in taps.enumerated() {
            try steps.append(steps[index].tapping(tap, at: Double(index + 1) * 100))
        }
        return steps
    }

    func live() throws -> LiveWorkout {
        try steps().last ?? JumpFixture.live(workout())
    }

    private func workout() throws -> Workout {
        let plank = try JumpFixture.row("Plank", sets: 3)
        let push = try JumpFixture.row("Push-up", sets: 3, rest: 60)
        let pull = try JumpFixture.row("Pull-up", sets: 3, rest: 90)
        switch plan {
        case .lone:
            return Workout(exercises: [push, plank])
        case .sides:
            let squat = try JumpFixture.row("Bulgarian split squat", sets: 3)
            return Workout(exercises: [squat, plank])
        case .superset:
            var workout = Workout(exercises: [push, pull, plank])
            workout.join(push.id, .below)
            workout.setRestAfterRound(75, of: push.id)
            return workout
        case .three:
            let squat = try JumpFixture.row("Goblet squat", sets: 3)
            var workout = Workout(exercises: [push, pull, squat])
            workout.join(push.id, .below)
            workout.join(pull.id, .below)
            return workout
        case .unequal:
            var workout = Workout(exercises: [push, pull, plank])
            workout.join(push.id, .below)
            workout.exercises[1].plan.sets = 1
            return workout
        }
    }
}

extension LiveWorkout {
    /// `tap` made on the workout's own sets.
    fileprivate func tapping(_ tap: PartsFixture.Tap, at seconds: Double) throws -> Self {
        switch tap {
        case .log: return logged(at: seconds)
        case let .logAt(row, round): return did(.log(planned(row, round)), at: seconds)
        case let .swap(row, name): return try swapped(row, for: name, at: seconds)
        case let .unlog(row, round): return unlogged(row, round, at: seconds)
        case let .jump(row): return jumped(row, at: seconds)
        case let .sets(row, sets):
            var edited = workout
            edited.exercises[row].plan.sets = sets
            return handling(.edited(edited), at: JumpFixture.at(seconds)) ?? self
        }
    }

    /// Each row with its sets done and planned, a superset's joined by "+".
    var reading: String {
        var text = ""
        for (index, row) in workout.exercises.enumerated() {
            let progress = progress(of: row.id)
            if index > 0 {
                let above = workout.exercises[index - 1].supersetID
                text += above != nil && above == row.supersetID ? " + " : ", "
            }
            text += "\(row.exercise.name) \(progress.done)/\(progress.total)"
        }
        return text
    }
}
