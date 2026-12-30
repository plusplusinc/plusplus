import Foundation
import WorkoutStore
@testable import Session

/// The routine's edits and reads for the tests of a routine of one subroutine, which is most of
/// them.
extension AppSession {
    func setRoutine(_ subroutine: Subroutine) {
        setRoutine(Routine([subroutine]))
    }

    func toggleTrainingDay(_ day: Int) {
        toggleTrainingDay(day, in: routine.first.id)
    }

    func setTimes(_ times: WorkoutTimes) {
        setTimes(times, in: routine.first.id)
    }

    func reorderRoutine(_ ids: [Workout.ID]) {
        reorderRoutine(ids, in: routine.first.id)
    }

    func addToRoutine(_ workout: Workout.ID) {
        addToRoutine(workout, in: routine.first.id)
    }

    func removeFromRoutine(_ workout: Workout.ID) {
        removeFromRoutine(workout, in: routine.first.id)
    }

    func startNewInRoutine(named name: String = "") async {
        await startNewInRoutine(named: name, in: routine.first.id)
    }

    func routineOutlook() -> Subroutine.Outlook {
        outlook(of: routine.first)
    }
}
