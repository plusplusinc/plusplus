import Testing
import WorkoutStore
@testable import Session

/// A muscle group's screen pushed on Log from its Balance row, a workout made there pushed over
/// it, and the way from it to Workouts.
extension AppSessionScreenTests {
    private static let core = WorkoutFilter(muscleGroups: [.core])

    /// A session on Core's screen, and with it a workout of one plank made there, pushed over it.
    private func madeFromGroup() async throws -> AppSession {
        let session = session()
        session.showLog()
        session.openMuscleGroup(.core)
        await session.startNew(from: Self.core, pushing: .groupWorkout(.core))
        var made = session.current
        try made.exercises.append(WorkoutExercise(
            exercise: #require(Exercise.builtIn(id: "plank")),
            weightUnit: .pounds,
        ))
        session.save(made)
        return session
    }

    @Test("A workout made from a muscle group is pushed over it, Add exercise coming up on it")
    func createFromGroup() async {
        let session = session()
        session.showLog()
        session.openMuscleGroup(.core)
        #expect(session.screen == .muscleGroup(.core))
        #expect(session.screen.isPushed)
        #expect(session.showing == .log)
        await session.startNew(from: Self.core, pushing: .groupWorkout(.core))
        #expect(session.screen == .groupWorkout(.core))
        #expect(session.screen.isPushed)
        #expect(session.current.isEmpty)
        await session.takeAddExerciseOnShow(after: .zero) { false }
        #expect(session.addExercise != nil)
        #expect(session.addExerciseFilter.muscleGroups == [.core])
        session.popWorkout()
        #expect(session.screen == .muscleGroup(.core))
        session.popMuscleGroup()
        #expect(session.screen == .log)
    }

    @Test("A workout made from a muscle group and deleted goes back to it")
    func deleteOverGroup() async throws {
        let session = try await madeFromGroup()
        await session.delete(session.current.id)
        #expect(session.screen == .muscleGroup(.core))
    }

    @Test("Back past a workout to Log at once, from the back button's menu, goes to Log")
    func popBothAtOnce() async throws {
        let session = try await madeFromGroup()
        session.popMuscleGroup()
        #expect(session.screen == .log)
    }

    @Test("A group's screen counts what is saved, held only while a workout is pushed over it")
    func listHeldUnderWorkout() async throws {
        let session = try await madeFromGroup()
        #expect(session.listed(heldWhilePushed: []).isEmpty)
        session.popWorkout()
        #expect(session.listed(heldWhilePushed: []) == session.listed)
        #expect(session.listed.contains { $0.id == session.current.id })
    }

    @Test("A workout finished over a group's screen comes to a fresh Log; a plain back keeps it")
    func finishOverGroup() async throws {
        let session = try await madeFromGroup()
        #expect(session.logArrivals == 0)
        session.start(on: session.current.id)
        session.popMuscleGroup()
        #expect(session.screen == .groupWorkout(.core), "Nothing leaves a workout in progress")
        session.finish()
        session.showLog()
        #expect(session.screen == .log)
        #expect(session.justFinished != nil)
        #expect(session.logArrivals == 1)
    }

    @Test("From a group's screen Workouts opens narrowed to it, once")
    func workoutsNarrowed() {
        let session = session()
        session.showLog()
        session.openMuscleGroup(.core)
        session.showWorkouts(narrowedBy: Self.core)
        #expect(session.screen == .workouts)
        #expect(session.workoutsFilter == Self.core)
        session.takeWorkoutsFilter()
        session.showLog()
        session.showWorkouts()
        #expect(session.workoutsFilter == nil)
    }

    @Test("The trip through the drawer keeps the filter for Workouts, and for no other place")
    func workoutsNarrowedThroughDrawer() {
        let session = session()
        let opening = AppSession.DrawerOpening(
            arrival: .seconds(1),
            holdBefore: .seconds(1),
            holdAfter: .seconds(1),
        )
        func goToWorkouts() {
            session.openMuscleGroup(.core)
            session.show(
                .workouts,
                narrowedBy: Self.core,
                throughDrawer: opening,
                markWait: .seconds(1),
            )
        }
        session.showLog()
        goToWorkouts()
        session.showLog()
        #expect(session.workoutsFilter == nil, "Log was chosen in the drawer instead")
        goToWorkouts()
        session.closeDrawer()
        #expect(session.screen == .workouts)
        #expect(session.workoutsFilter == Self.core)
    }
}
