import Foundation
import Testing
@testable import WorkoutRules

/// Sets added to an exercise jumped to once it is done, with another up: they wait their turn.
@Suite("Edits once a jump is done")
struct JumpEditTests {
    private func edited(
        _ live: LiveWorkout,
        at seconds: Double = 500,
        _ edit: (inout Workout) -> Void,
    ) throws -> LiveWorkout {
        var workout = live.workout
        edit(&workout)
        return try #require(live.handling(.edited(workout), at: JumpFixture.at(seconds)))
    }

    /// Bench's first set done, then push-up jumped to and finished: bench's second is up.
    private func finished() throws -> LiveWorkout {
        try JumpFixture.plain().logged(1).jumped(1, at: 200).logged(at: 300).logged(at: 400)
    }

    @Test("Its sets raised, the exercise up stays up, and the new set comes in its turn")
    func raised() throws {
        let live = try finished()
        #expect(live.current == "0.2")
        let raised = try edited(live) { $0.exercises[1].plan.sets = 3 }
        #expect(raised.order == ["0.2", "1.3", "2.1", "2.2"])
    }

    @Test("Raised while one of its sets is left, it stays the one up")
    func raisedUnfinished() throws {
        let live = try JumpFixture.plain().logged(1).jumped(1, at: 200).logged(at: 300)
        let raised = try edited(live) { $0.exercises[1].plan.sets = 3 }
        #expect(raised.order == ["1.2", "1.3", "0.2", "2.1", "2.2"])
        #expect(raised.workoutSession.jump == live.workoutSession.jump)
    }

    @Test("Another exercise joined to it, new or moved in, comes in its turn")
    func joined() throws {
        let live = try finished()
        let moved = try edited(live) { $0.join($0.exercises[1].id, .below) }
        #expect(moved.order == ["0.2", "2.1", "2.2"])
        let added = try edited(live) {
            try? $0.exercises.insert(JumpFixture.row("Pull-up"), at: 2)
            $0.join($0.exercises[1].id, .below)
        }
        #expect(added.order == ["0.2", "2.1", "2.2", "3.1", "3.2"])
    }

    @Test("Jumped back up the list to it, the exercise up below it stays up")
    func above() throws {
        let live = try JumpFixture.plain().logged(1).jumped(1, at: 200).logged(at: 300)
            .jumped(0, at: 320).logged(at: 400)
        #expect(live.current == "1.2")
        let raised = try edited(live) { $0.exercises[0].plan.sets = 3 }
        #expect(raised.order == ["1.2", "0.3", "2.1", "2.2"])
    }

    @Test("With every set done, a set added is up")
    func allDone() throws {
        var live = try finished()
        for step in 5 ... 7 {
            live = live.logged(at: Double(step) * 100)
        }
        #expect(live.isDone)
        #expect(try edited(live, at: 900) { $0.exercises[1].plan.sets = 3 }.order == ["1.3"])
    }

    @Test("The rest after its last set runs on, and the count of the set up is left alone")
    func clock() throws {
        let live = try finished()
        #expect(live.rests(at: 410))
        let raised = try edited(live, at: 410) { $0.exercises[1].plan.sets = 3 }
        #expect(raised.rest() == live.rest())
        let plank = try JumpFixture.plain().logged(2).jumped(2, at: 210)
            .jumped(1, at: 211).logged(at: 300).logged(at: 400)
        let counting = try #require(plank.handling(.arrived, at: JumpFixture.at(480)))
        #expect(counting.timedSet?.set == counting.planned(2, 1))
        let later = try edited(counting, at: 490) { $0.exercises[1].plan.sets = 3 }
        #expect(later.workoutSession.count == counting.workoutSession.count)
    }

    @Test("The rest after its last set keeps its own length", arguments: [15, 180])
    func ownRest(_ seconds: Int) throws {
        var plain = try JumpFixture.plain()
        plain.workout.exercises[1].setRest(seconds)
        for jumped in [
            plain.logged(1).jumped(1, at: 200),
            plain.jumped(2, at: 5)
                .logged(at: 100).logged(at: 200).jumped(1, at: 210),
        ] {
            let live = jumped.logged(at: 300).logged(at: 400)
            let raised = try edited(live, at: 405) { $0.exercises[1].plan.sets = 3 }
            #expect(raised.currentSet == live.currentSet)
            #expect(raised.rest() == live.rest())
            let last = live.planned(1, 2)
            let step = live.step(
                logging: last,
                after: live.workoutSession.sets.dropLast()
                    .map(\.planned),
            )
            guard case let .nextExercise(_, way) = step else {
                Issue.record("\(step)")
                continue
            }
            #expect(way.isBack)
            #expect(live.restLength(after: last, leadingTo: step) == seconds)
            #expect(raised.restLength(after: last, leadingTo: step) == seconds)
        }
    }

    @Test("Its last set taken back after the raise is up again")
    func unlogged() throws {
        let raised = try edited(finished()) { $0.exercises[1].plan.sets = 3 }
        #expect(raised.unlogged(1, 2, at: 510).order.first == "1.2")
        #expect(try finished().unlogged(1, 2, at: 410).order == ["1.2", "0.2", "2.1", "2.2"])
    }
}
