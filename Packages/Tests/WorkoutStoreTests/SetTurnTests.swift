import Foundation
import Testing
@testable import WorkoutRules

/// A number of the current set changed by turning the Watch's crown: what each step comes to,
/// how far it can go, and which numbers take it.
@Suite("Set turned on the crown")
struct SetTurnTests {
    /// Bench press at `reps` and `weight`, its first set up.
    static func live(reps: Int = 5, _ weight: Weight) throws -> LiveWorkout {
        let row = try WorkoutExercise.builtIn("Barbell bench press") {
            $0.target = .reps(reps)
            $0.weight = weight
        }
        return SetNumbersTests.live(Workout(exercises: [row]))
    }

    /// The current set's numbers with `part` turned by `steps`; as they are where it can't be.
    static func turned(
        _ live: LiveWorkout,
        _ part: PlanPart,
        by steps: Int,
    ) throws -> SetNumbers {
        let set = try #require(live.currentSet)
        var live = live
        if let action = live.turning(part, of: set, by: steps) {
            live.workoutSession = try #require(live.applying(action, at: SetNumbersTests.at(5)))
        }
        return try #require(live.numbers(of: set))
    }

    @Test("A bar turns by 5 lb, or 2.5 kg, in the set's own unit, and reps by one", arguments: [
        (Weight(45, .pounds), 1, Weight(50, .pounds)),
        (Weight(45, .pounds), -3, Weight(30, .pounds)),
        (Weight(27.5, .pounds), 1, Weight(30, .pounds)),
        (Weight(27.5, .pounds), -2, Weight(20, .pounds)),
        (Weight(40, .kilograms), 3, Weight(47.5, .kilograms)),
    ])
    func weightSteps(from: Weight, steps: Int, to: Weight) throws {
        let live = try Self.live(from)
        #expect(try Self.turned(live, .weight, by: steps)
            == SetNumbers(target: .reps(5), weight: to))
        #expect(try Self.turned(live, .target, by: 2)
            == SetNumbers(target: .reps(7), weight: from))
    }

    @Test("A weight shown in the other unit turns to that unit's marks, and is logged in it")
    func otherUnit() throws {
        let bench = try WorkoutExercise.builtIn("Barbell bench press") {
            $0.weight = Weight(45, .pounds)
        }
        let row = WorkoutExercise(
            exercise: bench.exercise.weighed(in: .kilograms),
            plan: bench.plan,
        )
        let live = SetNumbersTests.live(Workout(exercises: [row]))
        // 45 lb reads 20.4 kg.
        #expect(try Self.turned(live, .weight, by: 1).weight == Weight(22.5, .kilograms))
        #expect(try Self.turned(live, .weight, by: -1).weight == Weight(20, .kilograms))
    }

    @Test("A turn past an end stops there, and the steps left reach it exactly", arguments: [
        PlanPart.target, .weight,
    ])
    func limits(part: PlanPart) throws {
        let live = try Self.live(reps: 3, Weight(27.5, .pounds))
        let set = try #require(live.currentSet)
        let left = live.turns(part, of: set)
        for end in [left.lowerBound, left.upperBound] {
            let atEnd = try Self.turned(live, part, by: end)
            #expect(try Self.turned(live, part, by: end * 2) == atEnd)
            #expect(try Self.turned(live, part, by: end - end.signum()) != atEnd)
        }
        #expect(try Self.turned(live, .target, by: -50).target == .reps(1))
        #expect(try Self.turned(live, .weight, by: -50).weight == Weight(0, .pounds))
    }

    @Test("One set's own number turns; the plan and the next set keep theirs")
    func ownNumberTurns() throws {
        var live = try Self.live(Weight(45, .pounds))
        live.workout.exercises[0].plan.repsBySet = SetValues(isVariable: true, values: [12, 10, 8])
        let first = try #require(live.currentSet)
        #expect(try Self.turned(live, .target, by: -1).target == .reps(11))
        let action = try #require(live.turning(.target, of: first, by: -1))
        let held = try #require(live.handling(.did(action), at: SetNumbersTests.at(5)))
        #expect(held.workout == live.workout)
        #expect(held.numbers(of: SetNumbersTests.set(live, round: 2))?.target == .reps(10))
    }

    @Test("The page offers the numbers the phone's sheet steps, and only while they show")
    func offered() throws {
        #expect(try WatchFaceTests.face(.set).turns == [.target, .weight])
        #expect(try WatchFaceTests.face(.perSide).turns == [.target, .weight])
        // Push-ups hold no weight.
        let (pushUps, at) = WatchFixture.run(WatchFixture.pushDayWorkout, sets: 4, then: 50)
        #expect(pushUps.watchFace(at: at)?.turns == [.target])
        #expect(try WatchFaceTests.face(.paused).turns == [.target, .weight])
        for fixture in [WatchFixture.startIn, .resting, .timed, .next, .allLogged] {
            #expect(try WatchFaceTests.face(fixture).turns.isEmpty, "\(fixture)")
        }
        let (timed, _) = WatchFixture.timed.live
        let set = try #require(timed.currentSet)
        #expect(timed.turning(.target, of: set, by: 1) == nil)
    }

    @Test("A turned number reads on the page, its slot the same, so nothing swaps under it")
    func turnedFace() throws {
        var (live, now) = WatchFixture.set.live
        let set = try #require(live.currentSet)
        let before = try #require(live.watchFace(at: now, locale: WatchFaceTests.locale))
        let action = try #require(live.turning(.target, of: set, by: -1))
        live.workoutSession = try #require(live.applying(action, at: now))
        let after = try #require(live.watchFace(at: now, locale: WatchFaceTests.locale))
        #expect(after.middle == .figures([
            PlanFigure(number: "4", unit: "reps"), PlanFigure(number: "45", unit: "lb"),
        ]))
        #expect(after.plannedFigures == before.plannedFigures)
        #expect(after.set == set)
    }

    @Test("A change of one value leaves the other as the device hearing it has it")
    func changesOneValue() throws {
        let live = try Self.live(Weight(45, .pounds))
        let set = try #require(live.currentSet)
        let wrist = try #require(live.turning(.target, of: set, by: -1))
        let phone = SetNumbers(target: .reps(5), weight: Weight(60, .pounds))
        var heard = live
        heard.workoutSession = live.changing(set, to: phone)
        heard.workoutSession = try #require(heard.applying(wrist, at: SetNumbersTests.at(6)))
        #expect(heard.numbers(of: set)
            == SetNumbers(target: .reps(4), weight: Weight(60, .pounds)))
        #expect(WireAction(wrist).action == wrist)
    }

    @Test("Back on the plan's reps, the set's own weight stays, which an older phone also takes")
    func backOnThePlanKeepsTheOther() throws {
        var live = try Self.live(Weight(45, .pounds))
        let set = try #require(live.currentSet)
        let planned = try #require(live.numbers(of: set))
        for (part, steps) in [(PlanPart.weight, 1), (.target, -1)] {
            let turn = try #require(live.turning(part, of: set, by: steps))
            live.workoutSession = try #require(live.applying(turn, at: SetNumbersTests.at(6)))
        }
        let heavier = try #require(live.numbers(of: set)?.weight)
        #expect(heavier != planned.weight)
        guard case let .change(_, numbers, part) = live.turning(.target, of: set, by: 1)
        else {
            Issue.record("the turn back is a change")
            return
        }
        #expect(part == .target)
        #expect(numbers == SetNumbers(target: planned.target, weight: heavier))
    }

    @Test("Turns of one number held for the phone are held as the last, in order with the rest")
    func heldAsLast() throws {
        var linked = LinkedWorkout(
            alone: WatchFixture.benchWorkout,
            startedAt: WatchFixture.start,
        )
        let set = try #require(linked.live?.currentSet)
        for (part, steps) in [(PlanPart.target, -1), (.target, -1), (.weight, 1), (.weight, 1)] {
            let action = try #require(linked.live?.turning(part, of: set, by: steps))
            linked.act(action, at: WatchFixture.start + 10)
        }
        // Numbered on, as a number the phone has heard is never used again.
        #expect(linked.pending.map(\.seq) == [2, 4])
        #expect(linked.live?.numbers(of: set)
            == SetNumbers(target: .reps(3), weight: Weight(55, .pounds)))
        linked.act(.log(set), at: WatchFixture.start + 12)
        #expect(linked.live?.workoutSession.sets.first?.numbers
            == SetNumbers(target: .reps(3), weight: Weight(55, .pounds)))
    }
}
