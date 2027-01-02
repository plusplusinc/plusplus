import Foundation
import Testing
@testable import WorkoutRules

/// Another exercise in a row's place: what stays the row's, and what becomes the new exercise's.
@Suite("Swapping a row's exercise")
struct WorkoutSwapTests {
    /// `row` swapped for the built-in named `name`, as Add would make a row of it.
    private func swapped(_ row: WorkoutExercise, for name: String) throws -> WorkoutExercise {
        try row.swapped(for: .builtIn(name), in: .builtIn)
    }

    @Test("""
    The row keeps its id, place, superset, section, and sets; its partner and the rest are \
    untouched
    """)
    func staysTheRow() throws {
        var workout = try Workout(exercises: [
            .builtIn("Plank"),
            .builtIn("Push-up") { $0.sets = 5 },
            .builtIn("Pull-up"),
        ])
        workout.join(workout.exercises[1].id, .below)
        workout.setRestAfterRound(75, of: workout.exercises[1].id)
        workout.startSection(at: workout.exercises[1].id)
        let before = workout
        try workout.swap(before.exercises[1].id, for: .builtIn("Dumbbell row"), in: .builtIn)
        let row = workout.exercises[1]
        #expect(row.sectionID == workout.sections.last?.id)
        #expect(row.exercise.name == "Dumbbell row")
        #expect(row.id == before.exercises[1].id)
        #expect(row.supersetID == before.exercises[1].supersetID)
        #expect(row.roundRest == .byHand(seconds: 75))
        #expect(row.plan.sets == 5)
        #expect(workout.exercises[0] == before.exercises[0])
        #expect(workout.exercises[2] == before.exercises[2])
        #expect(before.rowsSwapped(in: workout) == [row.id])
    }

    @Test("Drawn as it was, the row reads as before the swap, and nothing else moves back")
    func drawnAsItWas() throws {
        var workout = try Workout(exercises: [.builtIn("Push-up"), .builtIn("Plank")])
        let before = workout
        try workout.swap(before.exercises[0].id, for: .builtIn("Pull-up"), in: .builtIn)
        workout.exercises[1].plan.sets = 5
        let drawn = workout.drawing(before.exercises[0])
        #expect(drawn.exercises[0] == before.exercises[0])
        #expect(drawn.exercises[1].plan.sets == 5)
        #expect(workout.drawing(nil) == workout)
        // Removed meanwhile, it stays gone.
        workout.remove(before.exercises[0].id)
        #expect(workout.drawing(before.exercises[0]) == workout)
    }

    @Test("VoiceOver hears what became what")
    func announcement() {
        #expect(swapAnnouncement(from: "Push-up", to: "Decline push-up")
            == "Swapped Push-up for Decline push-up")
    }

    @Test("A row gone, or one of that exercise already, changes nothing")
    func nothingToSwap() throws {
        let workout = try Workout(exercises: [.builtIn("Push-up") { $0.target = .reps(17) }])
        var swapped = workout
        try swapped.swap(UUID(), for: .builtIn("Pull-up"), in: .builtIn)
        try swapped.swap(workout.exercises[0].id, for: .builtIn("Push-up"), in: .builtIn)
        #expect(swapped == workout)
        #expect(workout.rowsSwapped(in: swapped).isEmpty)
    }

    @Test("Measured the same way, its target stays, and its sets' own numbers")
    func sameMeasure() throws {
        var row = try WorkoutExercise.builtIn("Push-up") { $0.target = .reps(17) }
        #expect(try swapped(row, for: "Pull-up").plan.target == .reps(17))
        row.setVariable(true, .target)
        row.step(.target, round: 3, by: .down)
        let new = try swapped(row, for: "Pull-up")
        #expect(new.isVariable(.target))
        #expect(new.rounds.map { new.plannedNumbers(round: $0).target }
            == [.reps(17), .reps(17), .reps(16)])
    }

    @Test("Measured another way, it takes the new exercise's own start")
    func otherMeasure() throws {
        var row = try WorkoutExercise.builtIn("Push-up") { $0.sets = 4 }
        row.setVariable(true, .target)
        let start = try WorkoutExercise.builtIn("Plank") { $0.target = .time(seconds: 75) }
        let new = row.swapped(for: start, in: .builtIn)
        #expect(new.plan.target == .time(seconds: 75))
        #expect(!new.isVariable(.target))
        #expect(new.plan.repsBySet == start.plan.repsBySet, "None of the old one's reps are kept")
        #expect(new.plan.sets == 4)
    }

    @Test("A weight stays where both hold the same kind of thing, its own by set too")
    func sameLoad() throws {
        var row = try WorkoutExercise.builtIn("Biceps curl") { $0.weight = Weight(27.5, .pounds) }
        #expect(try swapped(row, for: "Hammer curl").plan.weight == Weight(27.5, .pounds))
        row.setVariable(true, .weight)
        row.set(.weight, round: 2, to: 20)
        let new = try swapped(row, for: "Hammer curl")
        #expect(new.rounds.map { new.plannedNumbers(round: $0).weight?.amount }
            == [27.5, 20, 27.5])
    }

    @Test(
        "A weight is the new exercise's where it holds another thing, or either holds none",
        arguments: [
            ("Biceps curl", "Barbell row"),
            ("Dumbbell row", "Kettlebell swing"),
            ("Push-up", "Biceps curl"),
            ("Biceps curl", "Push-up"),
        ],
    )
    func otherLoad(old: String, new: String) throws {
        var row = try WorkoutExercise.builtIn(old) { plan in
            plan.weight = plan.weight.map { _ in Weight(95, .pounds) }
        }
        if row.plan.weight != nil {
            row.setVariable(true, .weight)
        }
        let start = try WorkoutExercise.builtIn(new)
        let swapped = row.swapped(for: start, in: .builtIn)
        #expect(swapped.plan.weight == start.plan.weight)
        #expect(swapped.plan.weightBySet == start.plan.weightBySet)
    }

    @Test("A ride's heart rate stays with another ride, and goes with anything else")
    func heartRate() throws {
        let ride = try WorkoutExercise.builtIn("Stationary bike ride") {
            $0.heartRateTarget = .zone(4)
        }
        #expect(try swapped(ride, for: "Cycling").plan.heartRateTarget == .zone(4))
        #expect(try swapped(ride, for: "Plank").plan.heartRateTarget == nil)
        #expect(try swapped(.builtIn("Plank"), for: "Cycling").plan.heartRateTarget == .neverSet)
    }

    @Test("A rest set by hand stays, and an automatic one follows the new exercise")
    func rest() throws {
        var row = try WorkoutExercise.builtIn("Barbell bench press")
        let auto = try swapped(row, for: "Biceps curl")
        #expect(auto.isRestAuto)
        #expect(auto.rest != row.rest)
        #expect(try auto.rest == WorkoutExercise.builtIn("Biceps curl") {
            $0.target = row.plan.target
        }.rest)

        row.setRest(135)
        #expect(try swapped(row, for: "Biceps curl").rest == 135)
        #expect(try swapped(row, for: "Pigeon stretch").rest == 135)

        row.isRestAuto = true
        #expect(try swapped(row, for: "Biceps curl").plan.rest == .auto(kept: 135))
    }

    @Test("A rest an exercise came with is not one set by hand: swapped back, it is Auto again")
    func shippedRest() throws {
        let row = try WorkoutExercise.builtIn("Push-up")
        let running = try swapped(row, for: "Running")
        #expect(running.plan.rest == .byHand(seconds: 60))
        #expect(try swapped(running, for: "Push-up").isRestAuto)
    }

    @Test("A superset's automatic rest follows its members")
    func roundRest() throws {
        var workout = try Workout(exercises: [
            .builtIn("Biceps curl") { $0.target = .reps(5) }, .builtIn("Hammer curl"),
        ])
        let row = workout.exercises[0].id
        workout.join(row, .below)
        var fresh = try Workout(exercises: [
            .builtIn("Barbell bench press") { $0.target = .reps(5) }, .builtIn("Hammer curl"),
        ])
        fresh.join(fresh.exercises[0].id, .below)
        #expect(workout.restAfterRound(of: row) != fresh.restAfterRound(of: fresh.exercises[0].id))
        try workout.swap(row, for: .builtIn("Barbell bench press"), in: .builtIn)
        #expect(workout.restAfterRound(of: row) == fresh.restAfterRound(of: fresh.exercises[0].id))
    }

    @Test("Swapped back, the row is as it was")
    func swappedBack() throws {
        var workout = try Workout(exercises: [.builtIn("Push-up") { $0.target = .reps(17) }])
        let before = workout
        let row = before.exercises[0].id
        try workout.swap(row, for: .builtIn("Incline push-up"), in: .builtIn)
        try workout.swap(row, for: .builtIn("Push-up"), in: .builtIn)
        #expect(workout == before)
    }
}
