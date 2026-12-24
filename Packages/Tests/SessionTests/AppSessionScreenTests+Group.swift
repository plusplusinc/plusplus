import Testing
import WorkoutStore
@testable import Session

/// A muscle group's screen pushed on Log from its Balance row, and a workout pushed over it.
extension AppSessionScreenTests {
    @Test("A workout opened from a muscle group goes back to it, deleted or not, then to Log")
    func openFromGroup() async {
        let session = session()
        session.showLog()
        session.openMuscleGroup(.core)
        #expect(session.screen == .muscleGroup(.core))
        #expect(session.screen.isPushed)
        #expect(session.showing == .log)
        await session.open(saved.id, weightUnit: .pounds, pushing: .groupWorkout(.core))
        #expect(session.screen.isPushed)
        #expect(session.current.id == saved.id)
        session.popWorkout()
        #expect(session.screen == .muscleGroup(.core))
        await session.open(saved.id, weightUnit: .pounds, pushing: .groupWorkout(.core))
        await session.delete(saved.id)
        #expect(session.screen == .muscleGroup(.core))
        session.popMuscleGroup()
        #expect(session.screen == .log)
    }

    @Test("Back past a workout to Log at once, from the back button's menu, goes to Log")
    func popBothAtOnce() async {
        let session = session()
        session.showLog()
        session.openMuscleGroup(.core)
        await session.open(saved.id, weightUnit: .pounds, pushing: .groupWorkout(.core))
        session.popMuscleGroup()
        #expect(session.screen == .log)
    }

    @Test("A group's screen lists what is saved, held only while a workout is pushed over it")
    func listHeldUnderWorkout() async {
        let session = session()
        session.showLog()
        session.openMuscleGroup(.core)
        #expect(session.listed(heldWhilePushed: []) == session.listed)
        await session.open(saved.id, weightUnit: .pounds, pushing: .groupWorkout(.core))
        #expect(session.listed(heldWhilePushed: []).isEmpty)
    }

    @Test("A workout made from a muscle group is pushed over it, Add exercise coming up on it")
    func createFromGroup() async {
        let session = session()
        session.showLog()
        session.openMuscleGroup(.core)
        await session.startNew(
            from: WorkoutFilter(muscleGroups: [.core]),
            pushing: .groupWorkout(.core),
        )
        #expect(session.screen == .groupWorkout(.core))
        #expect(session.current.isEmpty)
        await session.takeAddExerciseOnShow(after: .zero) { false }
        #expect(session.addExercise != nil)
        #expect(session.addExerciseFilter.muscleGroups == [.core])
        session.popWorkout()
        #expect(session.screen == .muscleGroup(.core))
    }

    @Test("A workout picked to add to opens with Add exercise on the group, the open one too")
    func addToSaved() async {
        let session = session()
        session.showLog()
        session.openMuscleGroup(.core)
        for _ in 0 ..< 2 {
            await session.open(
                saved.id,
                weightUnit: .pounds,
                pushing: .groupWorkout(.core),
                adding: ExerciseFilter(muscleGroups: [.core]),
            )
            #expect(session.current.id == saved.id)
            await session.takeAddExerciseOnShow(after: .zero) { false }
            #expect(session.addExercise != nil)
            #expect(session.addExerciseFilter.muscleGroups == [.core])
            session.popWorkout()
            #expect(session.addExercise == nil)
        }
    }

    @Test("A workout finished over a group's screen comes to a fresh Log; a plain back keeps it")
    func finishOverGroup() async throws {
        let (session, _) = try sessionWithRow()
        session.showLog()
        session.openMuscleGroup(.core)
        let id = session.current.id
        await session.open(id, weightUnit: .pounds, pushing: .groupWorkout(.core))
        session.popMuscleGroup()
        #expect(session.logArrivals == 0)
        session.openMuscleGroup(.core)
        await session.open(id, weightUnit: .pounds, pushing: .groupWorkout(.core))
        session.start(on: id)
        session.popMuscleGroup()
        #expect(session.screen == .groupWorkout(.core), "Nothing leaves a workout in progress")
        session.finish()
        session.showLog()
        #expect(session.screen == .log)
        #expect(session.justFinished != nil)
        #expect(session.logArrivals == 1)
    }
}
