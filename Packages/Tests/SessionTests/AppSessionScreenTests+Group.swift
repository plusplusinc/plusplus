import Foundation
import Testing
import WorkoutStore
@testable import Session

/// A muscle group's screen pushed on Log from its Balance row, and the way from it to Workouts.
extension AppSessionScreenTests {
    private static let core = WorkoutFilter(muscleGroups: [.core])

    @Test("A muscle group's screen is pushed over Log, and back returns to it")
    func groupOverLog() {
        let session = session()
        session.showLog()
        session.openMuscleGroup(.core)
        #expect(session.screen == .muscleGroup(.core))
        #expect(session.screen.isPushed)
        #expect(session.showing == .log)
        session.popMuscleGroup()
        #expect(session.screen == .log)
    }

    @Test("A workout session opened from a group's screen goes back to it, or past it to Log")
    func workoutSessionOverGroup() {
        let session = session()
        session.showLog()
        session.openMuscleGroup(.core)
        let id = UUID()
        session.openWorkoutSession(id, from: .core)
        #expect(session.screen == .workoutSession(id, from: .core))
        #expect(session.screen.isPushed)
        #expect(session.showing == .log)
        session.popWorkoutSession()
        #expect(session.screen == .muscleGroup(.core))
        session.openWorkoutSession(id, from: .core)
        session.popMuscleGroup()
        #expect(session.screen == .log)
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
            session.showWorkouts(
                narrowedBy: Self.core,
                throughDrawer: opening,
                markWait: .seconds(1),
            )
        }
        session.showLog()
        goToWorkouts()
        session.showLog()
        #expect(session.workoutsFilter == nil, "Log was shown instead")
        goToWorkouts()
        session.closeDrawer()
        #expect(session.screen == .workouts)
        #expect(session.workoutsFilter == Self.core)
    }
}
