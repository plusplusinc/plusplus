import Foundation
import Testing
@testable import WorkoutStore

/// The walking lunge that shipped per side, which rows saved with it keep, beside the one offered
/// now, a set of which is both sides.
@Suite("A built-in no longer offered")
struct RetiredExerciseTests {
    private static let retiredID = "walking-lunge"
    private static let offeredID = "walking-lunge-alternating"
    private static let locale = Locale(identifier: "en_US")

    /// A store on disk, opened again for each use as a launch does.
    private static func inStore(_ body: (URL) async throws -> Void) async throws {
        let folder = try StoreRenameFixture.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        try await body(folder.appending(path: "PlusPlus.store"))
    }

    /// A workout of the old lunge, 2 × 12 per side, as saved before.
    private static func workout() throws -> Workout {
        var row = try WorkoutExercise(
            exercise: #require(Exercise.builtIn(id: retiredID)),
            weightUnit: .pounds,
        )
        (row.plan.sets, row.plan.target) = (2, .reps(12))
        return Workout(name: "Legs", exercises: [row])
    }

    @Test("Only the one with both sides in a set is offered, once, at 3 × 20")
    func offered() throws {
        for lunges in [
            Exercise.builtIn,
            ExerciseList.builtIn.all,
            ExerciseList.builtIn
                .matching("walking lunge"),
        ]
        .map({ $0.filter { $0.name == "Walking lunge" } }) {
            #expect(lunges.map(\.id) == [Self.offeredID])
        }
        let offered = try #require(ExerciseList.builtIn.exercise(id: Self.offeredID))
        #expect(!offered.isPerSide)
        #expect(offered.defaultPlan(in: .pounds).sets == 3)
        #expect(offered.defaultPlan(in: .pounds).target == .reps(20))
        let retired = try #require(ExerciseList.builtIn.exercise(id: Self.retiredID))
        #expect(retired.isPerSide)
        #expect(retired.defaultPlan(in: .pounds).target == .reps(10))
        #expect(Set(Exercise.retired.map(\.id)).isDisjoint(with: Exercise.builtIn.map(\.id)))
    }

    @Test("A saved one keeps its numbers and its sides, through a workout under way")
    func savedStaysPerSide() async throws {
        try await Self.inStore { url in
            let workout = try Self.workout()
            let row = workout.exercises[0]
            var started = WorkoutSession(
                workoutID: workout.id,
                workoutName: "Legs",
                startedAt: StoreWholeFixture.at(1000),
            )
            let left = PlannedSet(row: row.id, round: 1, side: .left)
            started = started.logging(left, of: row, at: StoreWholeFixture.at(1060))
            do {
                let store = try Store.open(at: url)
                try await store.save(workout)
                try await store.save(started)
            }

            let launch = try await Store.open(at: url).launch(weightUnit: .pounds)
            var live = try LiveWorkout(
                workout: #require(launch.workout),
                workoutSession: #require(launch.workoutSession),
            )
            #expect(live.workout.exercises.map(\.plan) == [row.plan])
            #expect(live.workout.exercises.map(\.exercise.isPerSide) == [true])
            #expect(live.workoutSession.sets == started.sets)
            var sides: [Side?] = []
            while let set = live.currentSet {
                sides.append(set.side)
                let row = live.workout.exercises[0]
                live.workoutSession = live.workoutSession.logging(
                    set,
                    of: row,
                    at: StoreWholeFixture.at(1100),
                )
            }
            #expect(sides == [.right, .left, .right])
            #expect(live.workoutSession.sets.map(\.numbers.target)
                == Array(repeating: .reps(12), count: 4))
            #expect(live.setsText(locale: Self.locale) == "2 of 2 sets")
        }
    }

    @Test("Its last numbers and customization stay its own: the one offered starts at 3 × 20")
    func numbersApart() async throws {
        try await Self.inStore { url in
            var workout = try Self.workout()
            let store = try Store.open(at: url)
            let last = LastNumbers(
                numbers: PlanNumbers(sets: 2, reps: 12),
                setAt: StoreWholeFixture.at(900),
            )
            try await store.save(workout, lastNumbers: [Self.retiredID: last])
            let shipped = try #require(Exercise.builtIn(id: Self.retiredID))
            var settings = shipped.settings
            settings.isPerSide = false
            try await store.save(Customization(of: shipped, to: settings))
            workout.exercises = []
            try await store.save(workout)

            let reopened = try Store.open(at: url)
            #expect(try await reopened.lastNumbers() == [Self.retiredID: last])
            let list = try await reopened.exercises()
            #expect(list.exercise(id: Self.retiredID)?.isPerSide == false)
            let offered = try #require(list.exercise(id: Self.offeredID))
            #expect(offered == Exercise.builtIn(id: Self.offeredID)?
                .weighed(in: list.equipment.weightUnit(of: offered.equipment))
                .measured(in: offered.distanceUnit))
        }
    }

    private static func renaming(_ id: String, to name: String) throws -> ExerciseList {
        var settings = try #require(Exercise.builtIn(id: id)).settings
        settings.name = name
        return ExerciseList.builtIn.customizing(id, to: settings)
    }

    @Test("The old one's new name is taken for every other exercise, not for itself")
    func renamedNameIsTaken() throws {
        let list = try Self.renaming(Self.retiredID, to: "Road lunge")
        for id in [nil, Self.offeredID, "push-up", "created:other"] {
            #expect(!CreatedExercise.canAdd(named: "road lunge", to: list, besides: id))
            #expect(CreatedExercise.canAdd(named: "Path lunge", to: list, besides: id))
        }
        #expect(CreatedExercise.canAdd(named: "Road lunge", to: list, besides: Self.retiredID))
        #expect(!CreatedExercise.canAdd(named: "Walking lunge", to: list, besides: "push-up"))
    }

    @Test(
        "Each saves with the name they share, unchanged, in another case, or gone back to",
        arguments: [retiredID, offeredID],
    )
    func sharedNameSaves(id: String) throws {
        let lists = try [
            .builtIn,
            Self.renaming(Self.retiredID, to: "Road lunge"),
            Self.renaming(Self.offeredID, to: "Road lunge"),
        ]
        for list in lists {
            for name in ["Walking lunge", "walking lunge"] {
                #expect(CreatedExercise.canAdd(named: name, to: list, besides: id))
            }
        }
    }

    @Test("Log compares each with its own: no gain for the one offered over 10 per side")
    func noFalseGain() {
        let before = LogFixture.workoutSession(daysAgo: 2, Side.allCases.map {
            LogFixture.set(Self.retiredID, .reps(10), LogFixture.pounds(20), side: $0)
        })
        let now = LogFixture.workoutSession(daysAgo: 0, [
            LogFixture.set(Self.offeredID, .reps(20), LogFixture.pounds(20)),
        ])
        let log = WorkoutLog(workoutSessions: [before, now])
        #expect(log.exercises(of: now, in: .builtIn).map(\.change) == [.first])
    }
}
