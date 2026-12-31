import Foundation
import Testing
@testable import WorkoutRules

/// A row given another exercise partway through a workout: where the workout is doesn't move,
/// what was done stays what it was, and what is left is the new exercise's.
@Suite("Swapped mid-workout")
struct LiveSwapTests {
    @Test("Two of three sets done: the set up and the count of sets stay, and the next log is new")
    func plainRow() throws {
        let live = try JumpFixture.live(Workout(exercises: [
            JumpFixture.row("Push-up", sets: 3), JumpFixture.row("Pull-up"),
        ])).logged(2)
        let swapped = try live.swapped(0, for: "Incline push-up", at: 400)
        #expect(swapped.currentSet == live.currentSet)
        #expect(swapped.setsTally == live.setsTally)
        #expect(swapped.order == live.order)
        #expect(swapped.workoutSession.sets == live.workoutSession.sets)
        let after = swapped.logged(at: 410)
        #expect(after.workoutSession.sets.map(\.exerciseName)
            == ["Push-up", "Push-up", "Incline push-up"])
        let items = after.workoutSession.loggedExercises(in: .builtIn)
        #expect(items.map(\.name) == ["Push-up", "Incline push-up"])
        #expect(items.map(\.rounds.count) == [2, 1])
    }

    @Test("Swapped back, the first exercise's sets count together")
    func swappedBack() throws {
        let live = try JumpFixture.live(Workout(exercises: [JumpFixture.row("Push-up", sets: 3)]))
            .logged(at: 100).swapped(0, for: "Incline push-up", at: 200)
            .logged(at: 210).swapped(0, for: "Push-up", at: 300)
            .logged(at: 310)
        #expect(live.isDone)
        let items = live.workoutSession.loggedExercises(in: .builtIn)
        #expect(items.map(\.name) == ["Push-up", "Incline push-up"])
        #expect(items.map { $0.rounds.map(\.round) } == [[1, 3], [2]])
    }

    @Test("A superset's member swapped partway: its partner, the round, and the order stay")
    func supersetMember() throws {
        // The bench press's two sets, then the superset's first.
        let live = try JumpFixture.superset().logged(3)
        let swapped = try live.swapped(1, for: "Incline push-up", at: 400)
        #expect(swapped.currentSet == live.currentSet)
        #expect(swapped.order == live.order)
        #expect(swapped.workout.exercises[2] == live.workout.exercises[2])
        let next = try #require(live.currentSet)
        #expect(swapped.step(logging: next) == live.step(logging: next))
    }

    @Test("A swap is offered while the exercise has a set left, and again once one is added")
    func offers() throws {
        var live = try JumpFixture.plain().logged(1)
        let row = live.workout.exercises[0].id
        #expect(live.offersSwap(of: row))
        live = live.logged(at: 200)
        #expect(!live.offersSwap(of: row))
        #expect(live.offersSwap(of: live.workout.exercises[1].id))
        live.workout.exercises[0].plan.sets = 3
        #expect(live.offersSwap(of: row))
    }

    @Test("Numbers set for the set up were the old exercise's, and go")
    func ownNumbers() throws {
        let live = try JumpFixture.plain().logged(1)
        let set = try #require(live.currentSet)
        let changed = live.did(
            .change(set, to: SetNumbers(target: .reps(3), weight: Weight(95, .pounds))),
            at: 300,
        )
        #expect(changed.workoutSession.ownNumbers != nil)
        let swapped = try changed.swapped(0, for: "Push-up", at: 310)
        #expect(swapped.workoutSession.ownNumbers == nil)
        #expect(swapped.numbers(of: set) == swapped.workout.exercises[0].plannedNumbers(round: 2))
    }
}

// MARK: - What was done

extension LiveSwapTests {
    @Test("The rounds done as other exercises read by each, and none once swapped back")
    func doneAsOthers() throws {
        let live = try JumpFixture.live(Workout(exercises: [JumpFixture.row("Push-up", sets: 4)]))
            .logged(2)
        let row = live.workout.exercises[0].id
        #expect(live.doneAsOthers(in: row).isEmpty)
        let once = try live.swapped(0, for: "Incline push-up", at: 300)
        #expect(once.doneAsOthers(in: row).map(\.name) == ["Push-up"])
        #expect(once.doneAsOthers(in: row).map(\.rounds) == [[1, 2]])
        let twice = try once.logged(at: 310).swapped(0, for: "Decline push-up", at: 400)
        #expect(twice.doneAsOthers(in: row).map(\.name) == ["Push-up", "Incline push-up"])
        #expect(twice.doneAsOthers(in: row).map(\.rounds) == [[1, 2], [3]])
        let back = try live.swapped(0, for: "Incline push-up", at: 300)
            .swapped(0, for: "Push-up", at: 310)
        #expect(back.doneAsOthers(in: row).isEmpty)
    }

    @Test("The sheet says which sets, or rounds, were done as what")
    func doneAsOthersInWords() {
        let locale = Locale(identifier: "en_US")
        func text(_ rounds: [Int], inRounds: Bool = false) -> String {
            DoneAsOther(exerciseID: "push-up", name: "Push-up", rounds: rounds)
                .text(inRounds: inRounds, locale: locale)
        }
        #expect(text([1]) == "Set 1 done as Push-up")
        #expect(text([2, 1], inRounds: true) == "Rounds 1 and 2 done as Push-up")
        #expect(text([1, 2, 3]) == "Sets 1, 2, and 3 done as Push-up")
    }

    @Test("A set done before is put right as the exercise it was, with its weight, or with none")
    func editableAsDone() throws {
        let weighted = try JumpFixture.plain().logged(1).swapped(0, for: "Push-up", at: 300)
        let first = weighted.planned(0, 1)
        #expect(weighted.doneAsAnother(first)?.exerciseName == "Barbell bench press")
        #expect(weighted.doneAsAnother(weighted.planned(0, 2)) == nil)
        let set = try #require(weighted.editableAsDone(first, in: .builtIn))
        #expect(set.row.exercise.name == "Barbell bench press")
        #expect(set.parts == [.target, .weight])
        // A change made there is taken.
        let changed = weighted.did(
            .change(first, to: SetNumbers(target: .reps(4), weight: Weight(100, .pounds))),
            at: 310,
        )
        #expect(changed.workoutSession.sets.first?.numbers
            == SetNumbers(target: .reps(4), weight: Weight(100, .pounds)))
        #expect(changed.workout == weighted.workout)

        let plain = try JumpFixture.plain().logged(3)
            .swapped(1, for: "Barbell bench press", at: 400)
        let push = plain.planned(1, 1)
        #expect(plain.editableAsDone(push, in: .builtIn)?.parts == [.target])
        #expect(plain.editableAsDone(plain.planned(0, 1), in: .builtIn) == nil)
    }

    @Test("Of a set done a side at a time, the side done before the swap is the old exercise's")
    func halfDone() throws {
        let live = try JumpFixture.sides().logged(1)
            .swapped(0, for: "Dumbbell row", at: 300).logged(at: 310)
        let row = live.workout.exercises[0].id
        #expect(live.workoutSession.sets.map(\.planned)
            == [live.planned(0, 1, .left), live.planned(0, 1, .right)])
        #expect(live.doneAsOthers(in: row).map(\.rounds) == [[1]])
        #expect(live.editableAsDone(live.planned(0, 1, .left), in: .builtIn)?.id
            == live.planned(0, 1, .left))
        #expect(live.editableAsDone(live.planned(0, 1, .right), in: .builtIn) == nil)
    }
}

// MARK: - Rests

extension LiveSwapTests {
    /// Bench press, its rest automatic, resting after its first set, or, in a superset with the
    /// curl where `joins`, after their first round.
    private static func resting(joins: Bool = false) throws -> LiveWorkout {
        var workout = try Workout(exercises: [
            .builtIn("Barbell bench press") { $0.target = .reps(5) }, .builtIn("Biceps curl"),
        ])
        if joins {
            workout.join(workout.exercises[0].id, .below)
        }
        let live = JumpFixture.live(workout)
        return joins ? live.logged(2) : live.logged(1)
    }

    @Test(
        "A rest running goes on unchanged, through one swap and another",
        arguments: [false, true],
    )
    func restHolds(joins: Bool) throws {
        let live = try Self.resting(joins: joins)
        let rest = try #require(live.rest())
        let now = Double(joins ? 200 : 100) + 20
        #expect(live.rests(at: now))
        // Unheld, the new exercise's own rest would run.
        let plain = try live.workout.swapped(0, for: "Hammer curl")
        #expect(LiveWorkout(workout: plain, workoutSession: live.workoutSession).rest() != rest)

        var swapped = try live.swapped(0, for: "Hammer curl", at: now)
        #expect(swapped.rest() == rest)
        swapped = try swapped.swapped(0, for: "Barbell back squat", at: now + 5)
        #expect(swapped.rest() == rest)
        swapped = try swapped.swapped(0, for: "Biceps curl", at: now + 10)
        #expect(swapped.rest() == rest)
        #expect(swapped.rests(at: rest.leaveClock - 0.5))
        #expect(!swapped.rests(at: rest.leaveClock + 0.5))
        // +15 s goes on from what runs.
        #expect(swapped.did(.extendRest(by: 15), at: now + 11).rest()?.length == rest.length + 15)
    }

    @Test("The rest with +15 s on it, or skipped a moment ago, goes on too")
    func tappedRestHolds() throws {
        let longer = try Self.resting().did(.extendRest(by: 15), at: 110)
        #expect(try longer.swapped(0, for: "Hammer curl", at: 120).rest() == longer.rest())
        let skipped = try Self.resting().did(.skipRest, at: 110)
        #expect(try skipped.swapped(0, for: "Hammer curl", at: 110.1).rest() == skipped.rest())
    }

    @Test("A swap to one that rests none ends the rest, and a swap back leaves it over")
    func restEnds() throws {
        let live = try Self.resting()
        let stretched = try live.swapped(0, for: "Doorway chest stretch", at: 120)
        #expect(!stretched.rests(at: 120))
        #expect(try !stretched.swapped(0, for: "Barbell bench press", at: 125).rests(at: 125))
    }

    @Test("A rest over stays over")
    func restOverStays() throws {
        let live = try JumpFixture.live(Workout(exercises: [.builtIn("Biceps curl")])).logged(1)
        let rest = try #require(live.rest())
        let now = rest.leaveClock + 5
        let swapped = try live.swapped(0, for: "Barbell back squat", at: now)
        #expect(!swapped.rests(at: now))
        #expect(swapped.currentSet == live.currentSet)
    }
}

// MARK: - Counts

extension LiveSwapTests {
    @Test(
        "A set counting, run out or not, ends with nothing logged; the new one starts over",
        arguments: [12.0, 39.5, 45],
    )
    func countEnds(seconds: Double) throws {
        let live = try TimedSetTests.started(TimedSetTests.workout())
        let counting = live.countStage(at: JumpFixture.at(seconds))
        #expect(counting == .counting)
        // Time to time.
        let timed = try live.swapped(0, for: "Side plank", at: seconds)
        #expect(timed.workoutSession.sets.isEmpty)
        #expect(timed.countStage(at: JumpFixture.at(seconds)) == .startIn)
        #expect(timed.timedSet?.added == 0)
        // Time to reps.
        let reps = try live.swapped(0, for: "Push-up", at: seconds)
        #expect(reps.workoutSession.sets.isEmpty)
        #expect(reps.timedSet == nil)
        #expect(reps.setCount.map { $0.startClock > seconds } ?? true)
    }

    @Test("A Start in before a set of reps goes on where the new exercise counts reps too")
    func startInStays() throws {
        let live = try TimedSetTests.begun(Workout(exercises: [.builtIn("Push-up")]))
        let swapped = try live.swapped(0, for: "Pull-up", at: 2)
        #expect(swapped.workoutSession.count == live.workoutSession.count)
        #expect(swapped.workoutSession.count != nil)
    }

    @Test(
        "Swapped in the Start in to another exercise: reps go on with it, a timed one restarts it",
    )
    func startInToAnotherExercise() throws {
        // The first exercise done, no rest before the second, whose Start in began at 100.
        var workout = try Workout(exercises: [
            JumpFixture.row("Push-up", sets: 1), JumpFixture.row("Pull-up", sets: 1),
        ])
        workout.exercises[0].plan.rest = .byHand(seconds: 0)
        let live = try #require(JumpFixture.live(workout).logged(at: 100)
            .handling(.arrived, at: JumpFixture.at(100)))
        let lead = WatchFixture.lead
        #expect(live.workoutSession.count?.startClock == 100 + lead)

        let reps = try live.swapped(1, for: "Chin-up", at: 104)
        #expect(reps.workoutSession.count?.startClock == 100 + lead)
        let timed = try live.swapped(1, for: "Side plank", at: 104)
        #expect(timed.workoutSession.count?.startClock == 104 + lead)
        #expect(timed.workoutSession.sets == live.workoutSession.sets)
    }
}

extension Workout {
    /// The row at `index` swapped for the built-in named `name`, as Add would make a row of it.
    func swapped(_ index: Int, for name: String) throws -> Workout {
        var swapped = self
        try swapped.swap(exercises[index].id, for: .builtIn(name), in: .builtIn)
        return swapped
    }
}

extension LiveWorkout {
    /// The same, as an edit `seconds` in.
    func swapped(_ index: Int, for name: String, at seconds: Double) throws -> LiveWorkout {
        try #require(handling(
            .edited(workout.swapped(index, for: name)),
            at: JumpFixture.at(seconds),
        ))
    }
}
