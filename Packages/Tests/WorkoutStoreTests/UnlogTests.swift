import Foundation
import Testing
@testable import WorkoutRules

/// Taking a logged set back: which set is next, and what of its log goes.
@Suite("Un-log a set")
struct UnlogTests {
    @Test("The newest set taken back is current again, and the order after it is as planned")
    func newest() throws {
        let before = try JumpFixture.plain().logged(1)
        let live = before.logged(at: 200)
        let unlogged = live.unlogged(0, 2, at: 210)
        #expect(unlogged.order == ["0.2", "1.1", "1.2", "2.1", "2.2"])
        #expect(unlogged.workoutSession.jump == nil)
        #expect(unlogged.workoutSession.sets.count == 1)
        #expect(unlogged.setsTally.done == 1)
        #expect(unlogged.setsTally.total == 6)
        #expect(unlogged.unlogged(0, 2, at: 220) == unlogged, "Heard twice")
    }

    @Test("In a superset, the newest taken back leaves the rounds as planned")
    func newestInSuperset() throws {
        let live = try JumpFixture.superset().logged(4)
        #expect(live.unlogged(2, 1, at: 410).order == ["2.1", "1.2", "2.2"])
    }

    @Test("An earlier set of the current exercise is current again, its count begun over")
    func sameExercise() throws {
        var live = try JumpFixture.plain()
        live.workout.exercises[0].plan.sets = 4
        live = live.logged(3)
        #expect(live.unlogged(0, 1, at: 400).order.prefix(3) == ["0.1", "0.4", "1.1"])
    }

    @Test("A set of another exercise comes round in its turn, the current one staying put")
    func otherExercise() throws {
        let live = try JumpFixture.plain().logged(3)
        #expect(live.current == "1.2")
        let unlogged = live.unlogged(0, 1, at: 400)
        #expect(unlogged.order == ["1.2", "0.1", "2.1", "2.2"])
        // The current set's own numbers and count are its own still.
        let plank = try #require(live.logged(at: 400).handling(.arrived, at: JumpFixture.at(500)))
        #expect(plank.timedSet != nil)
        #expect(plank.unlogged(0, 1, at: 510).timedSet == plank.timedSet)
    }

    @Test("A set taken back as a timed one runs out leaves its count, logged at its full time")
    func asCountRunsOut() throws {
        // Bench and push-up done, the plank counts from 506 to 536.
        let done = try JumpFixture.plain().logged(4)
        let count = SetCount(set: done.planned(2, 1), startClock: 506)
        let unlogged = done.did(.beginCount(count), at: 506).unlogged(0, 1, at: 535.8)
        let settled = try #require(unlogged.handling(.startLanded, at: JumpFixture.at(536)))
        #expect(settled.workoutSession.count == count)
        let logged = settled.logged(at: 536)
        #expect(logged.workoutSession.sets.last?.planned == done.planned(2, 1))
        #expect(logged.workoutSession.sets.last?.numbers.target == .time(seconds: 30))
        #expect(!logged.workoutSession.sets.map(\.planned).contains(done.planned(0, 1)))
    }

    @Test("A partner's earlier set comes after the current one")
    func partner() throws {
        let live = try JumpFixture.superset().logged(5)
        #expect(live.current == "2.2")
        #expect(live.unlogged(1, 1, at: 600).order == ["2.2", "1.1"])
    }

    @Test("With one side logged, that side goes; with both, a whole set takes both, a side its own")
    func sides() throws {
        let left = try JumpFixture.sides().logged(1)
        #expect(left.unlogged(0, 1, at: 110).order.first == "0.1L")
        let both = left.logged(at: 200)
        let whole = both.unlogged(0, 1, at: 210)
        #expect(whole.workoutSession.sets.isEmpty)
        #expect(whole.order.prefix(3) == ["0.1L", "0.1R", "0.2L"])
        let right = both.unlogged(0, 1, .right, at: 210)
        #expect(right.workoutSession.sets.map(\.side) == [.left])
        #expect(right.order.prefix(2) == ["0.1R", "0.2L"])
        #expect(both.unlogged(0, 1, .left, at: 210).order.prefix(2) == ["0.1L", "0.2L"])
    }

    @Test("The only set taken back leaves the workout on it, its time running on")
    func onlySet() throws {
        let unlogged = try JumpFixture.plain().logged(1).unlogged(0, 1, at: 110)
        #expect(unlogged.workoutSession.sets.isEmpty)
        #expect(unlogged.current == "0.1")
        #expect(unlogged.workoutSession.clock(at: JumpFixture.at(110)) == 110)
        let landed = unlogged.handling(.startLanded, at: JumpFixture.at(110))
        #expect(landed?.workoutSession.clock(at: JumpFixture.at(110)) == 110)
        #expect(landed?.workoutSession.count?.startClock == 110 + WatchFixture.lead)
    }

    @Test("After the last set is logged, any set taken back is the one left")
    func afterAll() throws {
        let all = try JumpFixture.plain().logged(6)
        #expect(all.isDone)
        for (row, round) in [(0, 1), (1, 2), (2, 2)] {
            let unlogged = all.unlogged(row, round, at: 700)
            #expect(unlogged.order == ["\(row).\(round)"])
            #expect(unlogged.logText == "Log last set")
            #expect(!unlogged.rests(at: 700))
            #expect(!unlogged.rests(at: 601))
        }
    }

    @Test("The rest after the newest goes, and the one before it stays over")
    func rests() throws {
        // Each set logged ten seconds into the rest before it, which is then still short of its
        // length.
        let live = try JumpFixture.plain().logged(at: 100).logged(at: 110)
        #expect(live.rests(at: 115))
        let unlogged = live.unlogged(0, 2, at: 115)
        #expect(!unlogged.rests(at: 115))
        #expect(unlogged.rest() == nil)
        var longer = unlogged.workout
        longer.exercises[0].setRest(600)
        #expect(unlogged.handling(.edited(longer), at: JumpFixture.at(116))?
            .rests(at: 116) == false)
    }

    @Test("A running rest runs on as an earlier set of another exercise is taken back")
    func runningRest() throws {
        let live = try JumpFixture.plain().logged(3)
        #expect(live.rests(at: 310))
        let unlogged = live.unlogged(0, 1, at: 310)
        #expect(unlogged.rest() == live.rest())
    }

    @Test("Its numbers go back to the plan's, and the next add no longer starts from them")
    func numbers() throws {
        let live = try JumpFixture.plain()
        let set = live.planned(0, 1)
        let logged = live.did(.log(set, done: SetNumbers(target: .reps(3), weight: nil)), at: 100)
        let id = live.workout.exercises[0].exercise.id
        #expect(logged.workoutSession.lastLogged(id) != nil)
        let unlogged = logged.unlogged(0, 1, at: 110)
        #expect(unlogged.numbers(of: set) == live.numbers(of: set))
        #expect(unlogged.workoutSession.ownNumbers == nil)
        #expect(unlogged.workoutSession.lastLogged(id) == nil)
    }

    @Test("A set of an exercise since removed goes, the current one staying put")
    func rowGone() throws {
        var live = try JumpFixture.plain().logged(3)
        let set = live.planned(0, 1)
        live.workout.remove(set.row)
        let current = live.currentSet
        let unlogged = live.did(.unlog(set), at: 400)
        #expect(unlogged.workoutSession.sets.count == 2)
        #expect(unlogged.currentSet == current)
    }

    @Test("Taking back the one late set doesn't leave the workout asking whether it is done")
    func leftOpen() throws {
        let live = try JumpFixture.plain().logged(at: 100).logged(at: 7200)
        let unlogged = live.unlogged(0, 2, at: 7400)
        #expect(unlogged.leftOpen(at: JumpFixture.at(7400)) == nil)
    }

    @Test("A set not logged, and a finished workout, change nothing")
    func refused() throws {
        let live = try JumpFixture.plain().logged(1)
        #expect(live.unlogged(1, 1, at: 200) == live)
        let finished = live.did(.finish, at: 200)
        #expect(finished.unlogged(0, 1, at: 300) == finished)
    }
}
