import Testing
@testable import Session
@testable import WorkoutStore

/// Add exercise closing with the workout it was opened on.
extension AppSessionAddExerciseTests {
    @Test("Another workout shown closes Add exercise, so a pick never lands in it")
    func anotherWorkoutClosesAddExercise() throws {
        let session = try sessionKeepingLegs()
        session.openAddExercise()
        session.show(saved, on: .workout)
        #expect(session.current.id == saved.id)
        #expect(session.addExercise == nil)
    }

    @Test("A finish, as the Watch's while Add exercise is open, closes Add exercise")
    func finishClosesAddExercise() throws {
        let session = try sessionKeepingLegs()
        session.start(on: session.current.id)
        session.openAddExercise()
        session.finish()
        #expect(session.workoutSession == nil)
        #expect(session.addExercise == nil)
    }
}
