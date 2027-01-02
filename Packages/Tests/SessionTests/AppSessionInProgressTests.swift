import Foundation
import Synchronization
import Testing
@testable import Session
@testable import WorkoutStore

/// Whether a workout is in progress, as the views over and under its screen read it: the launcher
/// for the screen staying on and the drawer's lock, which draws the hidden list again if told.
@Suite("A workout in progress, as other screens read it")
struct AppSessionInProgressTests {
    private static let workout: Workout = {
        var row = WorkoutExercise(exercise: Exercise.builtIn[0], weightUnit: .pounds)
        row.plan.sets = 2
        row.setRest(60)
        return Workout(name: "Push", exercises: [row])
    }()

    private static func session(in progress: WorkoutSession? = nil) -> AppSession {
        AppSession(
            workout: workout,
            workoutSession: progress,
            store: nil,
            namer: .muscleGroupsOnly,
        )
    }

    /// Whether `act` tells a view that reads both of a change, so that it draws again.
    private static func told(by session: AppSession, _ act: () -> Void) -> Bool {
        let told = Mutex(false)
        withObservationTracking {
            _ = session.isInProgress
            _ = session.isDrawerLocked
        } onChange: {
            told.withLock { $0 = true }
        }
        act()
        return told.withLock(\.self)
    }

    /// As an edit's is (`AppSessionEditTests`).
    @Test("A screen that draws as it hears of a logged set draws the set logged")
    func setIsInPlaceWhenHeard() {
        let session = Self.session()
        session.start(on: Self.workout.id)
        let drawn = Mutex<Int?>(nil)
        withObservationTracking { _ = session.workoutSession } onChange: {
            let heard = MainActor.assumeIsolated { session.workoutSession?.sets.count }
            drawn.withLock { $0 = heard }
        }

        session.log(PlannedSet(row: Self.workout.exercises[0].id, round: 1, side: nil))

        #expect(drawn.withLock(\.self) == 1)
    }

    @Test("Start and Discard are told to other screens; sets logged and rests skipped are not")
    func toldOnlyOfStartAndEnd() {
        let session = Self.session()
        let row = Self.workout.exercises[0].id
        #expect(!session.isInProgress)

        #expect(Self.told(by: session) { session.start(on: Self.workout.id) })
        #expect(session.isInProgress && session.isDrawerLocked)

        let toldOfSets = Self.told(by: session) {
            session.log(PlannedSet(row: row, round: 1, side: nil))
            session.skipRest()
            session.log(PlannedSet(row: row, round: 2, side: nil))
        }
        #expect(!toldOfSets)
        #expect(session.workoutSession?.sets.count == 2)
        #expect(session.isInProgress)

        #expect(Self.told(by: session) { session.discard() })
        #expect(!session.isInProgress && !session.isDrawerLocked)
    }

    @Test("A workout found in progress at launch is in progress from the first")
    func inProgressAtLaunch() {
        let progress = WorkoutSession(
            workoutID: Self.workout.id,
            workoutName: "Push",
            startedAt: .now,
        )
        #expect(Self.session(in: progress).isInProgress)
    }
}
