import Foundation
import SwiftData
import Testing
@testable import Session
@testable import WorkoutRules
@testable import WorkoutStore

/// A workout swapped partway through the app closing, a finish, and a set the Watch logged before
/// it heard of the swap.
extension AppSessionPartsTests {
    /// Each exercise as Log lists it, with its sets by the saved row's rounds.
    private static func listed(_ finished: WorkoutSession) -> [String] {
        finished.loggedExercises(in: .builtIn).map { item in
            "\(item.name) \(item.rounds.map { "\($0.round)" }.joined(separator: ","))"
        }
    }

    @Test(
        """
        Reopened partway, it shows the same parts, its next set logs in its own round, and \
        finished, Log lists each exercise once, with the sets done as it
        """,
        arguments: zip(Case.allCases, [
            ["Push-up 1", "Pull-up 1", "Incline push-up 2"],
            ["Push-up 1,2", "Pull-up 1", "Chin-up 2"],
            ["Push-up 1,3", "Incline push-up 2"],
        ]),
    )
    func reopensAndFinishes(swapped: Case, log: [String]) async throws {
        let container = try ModelContainer.inMemory()
        let store = { Store(modelContainer: container) }
        let before = try session(swapped, store: store())
        let parts = try #require(before.parts)
        await before.writesLanded()

        let launch = try await store().launch(weightUnit: .pounds)
        let session = try AppSession(
            workout: #require(launch.workout),
            workoutSession: launch.workoutSession,
            store: store(),
            namer: .muscleGroupsOnly,
        )
        #expect(session.parts == parts)

        try session.log(#require(session.parts?.shown.currentSet), at: Self.at(200))
        #expect(Self.logged(in: session) == swapped.logged + [swapped.current])
        session.finish(at: Self.at(210))
        await session.writesLanded()
        let finished = try #require(await store().finishedWorkoutSessions().first)
        #expect(Self.listed(finished) == log)
        #expect(Self.listed(finished).count == Set(finished.sets.map(\.exerciseID)).count)
        // The saved workout has one row for the exercise, its sets all of it.
        let saved = try #require(await store().launch(weightUnit: .pounds).workout)
        #expect(saved.exercises == session.current.exercises)
        #expect(saved.exercises.count == (swapped == .swappedBack ? 2 : 3))
    }

    @Test(
        "A part done with a weight in each hand says so, of an exercise created or customized",
        arguments: [true, false],
    )
    func readsEachHand(isCreated: Bool) throws {
        let bench = try #require(Exercise.builtIn(id: "barbell-bench-press"))
        var settings = bench.settings
        settings.equipment = [.dumbbells, .bench]
        let curl = CreatedExercise(
            name: "Curl at home", muscleGroups: [.arms], equipment: [.dumbbells], dumbbells: .two,
        )
        let list = ExerciseList(
            created: [curl],
            customizations: [Customization(of: bench, to: settings)],
        )
        let exercise = try #require(list.exercise(id: isCreated ? curl.id : bench.id))
        let row = WorkoutExercise(exercise: exercise, weightUnit: .pounds)
        let session = AppSession(
            workout: Workout(name: "Upper", exercises: [row]),
            exercises: list,
            store: nil,
            namer: .muscleGroupsOnly,
        )
        session.start(on: session.current.id, at: Self.at(0))
        try session.log(#require(session.parts?.shown.currentSet), at: Self.at(10))
        var edited = session.current
        let pushUp = try #require(Exercise.builtIn(id: "push-up"))
        edited.swap(
            row.id, for: WorkoutExercise(exercise: pushUp, weightUnit: .pounds), in: .builtIn,
        )
        session.send(.edited(edited), at: Self.at(20))

        let done = try #require(session.parts?.shown.workout.exercises.first)
        #expect(done.exercise.id == exercise.id)
        let english = Locale(identifier: "en_US")
        let weight = row.value(of: .weight, locale: english)
        #expect(weight.hasSuffix("/side"))
        #expect(done.value(of: .weight, locale: english) == weight)
    }

    @Test("A set the Watch did as the exercise before, heard after the swap, joins its part")
    func hearsASetBeforeTheSwap() throws {
        let session = try session(.firstOfSuperset)
        let first = try #require(session.workoutSession?.sets.first)
        let action = try Self.late(Spot(0, 2), in: session)
        var settles = 0
        session.attach(ShownScreen(
            id: UUID(),
            show: { _, store in
                settles += 1
                store()
            },
            showAction: { $1() },
        ))

        session.receiveWhole(action)
        #expect(settles == 1, "The screen settles on the parts as they are now")
        #expect(Self.logged(in: session) == [Spot(0, 1), Spot(1, 1), Spot(0, 2)])
        #expect(session.workoutSession?.sets.last?.exerciseID == first.exerciseID)
        let names = session.parts?.shown.workout.exercises.map {
            "\($0.exercise.name) \($0.plan.sets)"
        }
        #expect(names == [
            "Push-up 2", "Pull-up 2", "Incline push-up 1", "Pull-up 1", "Plank 3",
        ])
    }
}
