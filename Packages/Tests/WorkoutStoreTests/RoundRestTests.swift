import Foundation
import Testing
@testable import WorkoutRules

/// A superset's one rest after each round, shared by its members.
@Suite("Superset rest")
struct RoundRestTests {
    /// The rows named, the first two joined into a superset.
    private static func joined(_ names: String...) throws -> Workout {
        var workout = try Workout(exercises: names.map { try WorkoutExercise.builtIn($0) })
        workout.join(workout.exercises[0].id, .below)
        return workout
    }

    @Test("A superset rests its longest member's rest less 60 s, never under 30 s")
    func derived() throws {
        // Bench press 90 s and dumbbell row 90 s, no primary muscle shared: 30 s.
        let press = try Self.joined("Dumbbell bench press", "Dumbbell row")
        #expect(press.restAfterRound(of: press.exercises[0].id) == 30)
        // Barbell bench 150 s and dumbbell row 90 s: 90 s.
        let heavy = try Self.joined("Barbell bench press", "Dumbbell row")
        #expect(heavy.restAfterRound(of: heavy.exercises[1].id) == 90)
        // Two stretches rest none, never the 30 s floor.
        let stretches = try Self.joined("Pigeon stretch", "Hamstring stretch")
        #expect(stretches.restAfterRound(of: stretches.exercises[0].id) == 0)
        #expect(press.isRoundAuto(of: press.exercises[0].id))
    }

    @Test("Members sharing a primary muscle rest the longest member's full rest")
    func sharedMuscle() throws {
        let legs = try Self.joined("Barbell back squat", "Reverse lunge")
        #expect(legs.restAfterRound(of: legs.exercises[1].id) == 180)
    }

    @Test("Chest work and shoulder work rest in full, since a press of the chest loads both")
    func chestLoadsShoulders() throws {
        let press = try Self.joined("Overhead press", "Push-up")
        #expect(press.restAfterRound(of: press.exercises[0].id) == 90)
        // Someone's own, known only by their groups: a halo and a push-up, 60 s the longer.
        let halo = Self.made(.shoulders)
        #expect(Self.roundRest(halo, Self.made(.chest)) == 60)
        #expect(try Self.roundRest(halo, .builtIn("Push-up")) == 60)
    }

    @Test("Chest work rests less beside a pull for the back of the shoulders, or a stretch")
    func chestSparesRearShoulders() throws {
        for pushup in try [.builtIn("Push-up"), Self.made(.chest)] {
            for other in ["Face pull", "Forward arm circles"] {
                #expect(try Self.roundRest(pushup, .builtIn(other)) == 30, "\(other)")
            }
        }
    }

    /// One someone created, known only by its muscle group.
    private static func made(_ group: MuscleGroup) -> WorkoutExercise {
        let created = CreatedExercise(name: "Mine", muscleGroups: [group])
        return WorkoutExercise(exercise: Exercise(created: created), weightUnit: .pounds)
    }

    /// The rest after a round of the two joined.
    private static func roundRest(_ first: WorkoutExercise, _ second: WorkoutExercise) -> Int? {
        var workout = Workout(exercises: [first, second])
        workout.join(first.id, .below)
        return workout.restAfterRound(of: first.id)
    }

    @Test("A plain row has no superset rest")
    func plain() throws {
        let workout = try Self.joined("Push-up", "Plank", "Dumbbell row")
        let plain = workout.exercises[2].id
        #expect(workout.restAfterRound(of: plain) == nil)
        #expect(!workout.isRoundAuto(of: plain))
    }

    @Test("Stepping one member's rest steps every member's, 15 s, and turns Auto off")
    func shared() throws {
        var workout = try Self.joined("Barbell bench press", "Dumbbell row")
        let (first, second) = (workout.exercises[0].id, workout.exercises[1].id)
        workout.stepRestAfterRound(of: first, by: .up)
        #expect(workout.restAfterRound(of: second) == 105)
        #expect(!workout.isRoundAuto(of: second))
        // A member's own reps no longer move a rest set by hand.
        var bench = workout.exercises[0]
        for _ in 0 ..< 10 {
            bench.step(.target, by: .up)
        }
        workout.update(bench)
        #expect(workout.restAfterRound(of: first) == 105)
    }

    @Test("A row written back with new rounds keeps its superset's rest, whatever rest it carries")
    func updateKeepsRoundRest() throws {
        var workout = try Self.joined("Barbell bench press", "Dumbbell row")
        let (first, second) = (workout.exercises[0].id, workout.exercises[1].id)
        workout.stepRestAfterRound(of: first, by: .up)
        var bench = workout.exercises[0]
        bench.roundRest = .neverSet
        bench.plan.sets += 1
        workout.update(bench)
        #expect(workout.exercises.map(\.plan.sets) == [bench.plan.sets, bench.plan.sets])
        #expect(workout.restAfterRound(of: first) == 105)
        #expect(!workout.isRoundAuto(of: second))
    }

    @Test("Auto on derives the rest again; off brings back the one set by hand, on every member")
    func autoRemembers() throws {
        var workout = try Self.joined("Barbell bench press", "Dumbbell row")
        let (first, second) = (workout.exercises[0].id, workout.exercises[1].id)
        workout.stepRestAfterRound(of: first, by: .down)
        #expect(workout.restAfterRound(of: first) == 75)
        workout.setRoundAuto(true, of: second)
        #expect(workout.isRoundAuto(of: first))
        #expect(workout.restAfterRound(of: first) == 90)
        workout.setRoundAuto(false, of: first)
        #expect(workout.restAfterRound(of: second) == 75)
    }

    @Test("Auto turned off before any rest was set keeps the rest it reads")
    func autoOffKeepsReading() throws {
        var workout = try Self.joined("Barbell bench press", "Dumbbell row")
        let first = workout.exercises[0].id
        workout.setRoundAuto(false, of: first)
        #expect(workout.restAfterRound(of: first) == 90)
        var bench = workout.exercises[0]
        for _ in 0 ..< 10 {
            bench.step(.target, by: .up)
        }
        workout.update(bench)
        #expect(workout.restAfterRound(of: first) == 90)
    }

    @Test("Joining keeps each row's own rest; splitting brings it back, the superset's gone")
    func splitRestores() throws {
        var workout = try Workout(exercises: [
            WorkoutExercise.builtIn("Barbell bench press") {
                $0.rest = .byHand(seconds: 200)
            },
            WorkoutExercise.builtIn("Dumbbell row"),
        ])
        let (first, second) = (workout.exercises[0].id, workout.exercises[1].id)
        workout.join(first, .below)
        workout.stepRestAfterRound(of: first, by: .up)
        #expect(workout.exercises.map(\.rest) == [200, 90])
        workout.leaveSuperset(second)
        #expect(workout.exercises.map(\.rest) == [200, 90])
        #expect(workout.exercises.allSatisfy { $0.roundRest == .neverSet })
        #expect(workout.restAfterRound(of: first) == nil)
    }

    @Test("A row joining a superset takes its rest set by hand; a superset set by hand wins a join")
    func joinTakesSetRest() throws {
        var workout = try Self.joined("Barbell bench press", "Dumbbell row", "Biceps curl")
        let (first, third) = (workout.exercises[0].id, workout.exercises[2].id)
        workout.stepRestAfterRound(of: first, by: .up)
        workout.join(third, .above)
        #expect(workout.restAfterRound(of: third) == 105)
        #expect(!workout.isRoundAuto(of: third))
    }

    /// `joinTakesSetRest` joins by the action; this is the drag, through `move(_:to:)`.
    @Test("A row dropped into a superset takes its rest set by hand, and leaves it on the others")
    func droppedInTakesRest() throws {
        var workout = try Self.joined("Barbell bench press", "Dumbbell row", "Biceps curl")
        let ids = workout.exercises.map(\.id)
        workout.setRestAfterRound(105, of: ids[0])
        let moved = workout.move(ids[2], to: .before(ids[1]))
        #expect(moved)
        #expect(workout.exercises.map(\.roundRest) == Array(
            repeating: .byHand(seconds: 105),
            count: 3,
        ))
    }

    /// `derived`'s 30 s case is 90 s less 60, which needs no floor.
    @Test("A superset of short rests still rests 30 s after a round")
    func roundRestFloor() throws {
        var workout = try Workout(exercises: [
            WorkoutExercise.builtIn("Dumbbell bench press") { $0.rest = .byHand(seconds: 75) },
            WorkoutExercise.builtIn("Dumbbell row") { $0.rest = .byHand(seconds: 45) },
        ])
        workout.join(workout.exercises[0].id, .below)
        #expect(workout.restAfterRound(of: workout.exercises[0].id) == 30)
    }

    @Test("On Auto, a rest kept by either superset comes back after the two join")
    func joinKeepsPartnersRest() throws {
        var workout = try Self.joined("Barbell bench press", "Dumbbell row", "Biceps curl")
        let ids = workout.exercises.map(\.id)
        workout.setRestAfterRound(105, of: ids[0])
        workout.setRoundAuto(true, of: ids[0])
        workout.join(ids[2], .above)
        workout.setRoundAuto(false, of: ids[2])
        #expect(workout.restAfterRound(of: ids[2]) == 105)
    }
}
