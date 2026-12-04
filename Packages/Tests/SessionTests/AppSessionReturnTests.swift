import Foundation
import SwiftData
import Testing
@testable import Session
@testable import WorkoutStore

/// Back in the foreground (`AppSession.cameBack(after:isEditingText:weightUnit:calendar:)`):
/// after a short time away the app is where it was left; after a long one it shows the workout
/// the week plan has up, Pull, up every day and never done, unless something keeps it, and with
/// nothing up it stays where it was.
@Suite("Coming back to the app")
struct AppSessionReturnTests {
    private let container: ModelContainer
    private let push: Workout
    private let pull: Workout
    private let today = Date(timeIntervalSinceReferenceDate: 86400 * 1000)

    init() async throws {
        container = try WorkoutStoreContainer.make(mode: .inMemory, schema: Store.schema)
        let pushUp = try #require(Exercise.builtIn(id: "push-up"))
        push = Workout(
            name: "Push",
            exercises: [WorkoutExercise(exercise: pushUp, weightUnit: .pounds)],
        )
        pull = Workout(
            name: "Pull",
            exercises: [WorkoutExercise(exercise: pushUp, weightUnit: .pounds)],
        )
        let store = Store(modelContainer: container)
        try await store.save(pull, at: today.addingTimeInterval(-7200))
        try await store.save(push, at: today.addingTimeInterval(-3600))
        try await store.save(WeekPlan(trainingDays: Set(1 ... 7), order: [pull.id]))
    }

    /// On Push, opened since Pull was up, as after a short time away.
    private func session() -> AppSession {
        let session = AppSession(
            workout: push,
            store: Store(modelContainer: container),
            namer: .muscleGroupsOnly,
        )
        session.now = { today }
        return session
    }

    private func comeBack(
        _ session: AppSession,
        after away: TimeInterval,
        editing: Bool = false,
    ) async {
        await session.cameBack(
            after: away,
            isEditingText: { editing },
            weightUnit: .pounds,
            calendar: Calendar(identifier: .gregorian),
        )
    }

    @Test("Back after a short time away, the app is where it was left")
    func shortReturn() async {
        let session = session()
        session.showLog()
        await comeBack(session, after: Store.longAway - 1)
        #expect(session.screen == .log)
        #expect(session.current.id == push.id)
    }

    @Test("Back after a long time away, a new workout made on Week leaves its order for the one up")
    func longReturnFromWeekWorkout() async {
        let session = session()
        session.setWeekPlan(WeekPlan(trainingDays: Set(1 ... 7), order: [pull.id]))
        session.showWeek()
        await session.startNewInWeek()
        #expect(session.screen == .weekWorkout)
        await comeBack(session, after: Store.longAway)
        #expect(session.screen == .workout)
        #expect(session.current.id == pull.id)
        #expect(session.weekPlan.order == [pull.id])
    }

    @Test(
        "Back after a long time away on another workout, its drawer and sheet close for the one up",
    )
    func longReturnClosesSheets() async {
        let session = session()
        session.openAddExercise()
        session.openDrawer()
        await comeBack(session, after: Store.longAway)
        #expect(session.current.id == pull.id)
        #expect(session.screen == .workout)
        #expect(!session.isDrawerOpen)
        #expect(session.addExercise == nil)
    }

    @Test("Back after a long time away on Workouts, Log, or Routine, the workout up shows")
    func longReturnFromOtherScreens() async {
        let places: [(AppSession) -> Void] = [
            { $0.showWorkouts() }, { $0.showLog() }, { $0.showWeek() },
        ]
        for show in places {
            let session = session()
            show(session)
            #expect(session.screen != .workout)
            await comeBack(session, after: Store.longAway)
            #expect(session.screen == .workout)
            #expect(session.current.id == pull.id)
        }
    }

    @Test(
        "Back after a long time away on another workout, an exercise's sheet closes for the one up",
    )
    func longReturnClosesRowSheet() async {
        let session = session()
        session.openRowSheet(RowSheet(id: push.exercises[0].id))
        #expect(session.rowSheet != nil)
        await comeBack(session, after: Store.longAway)
        #expect(session.current.id == pull.id)
        #expect(session.rowSheet == nil)
    }

    @Test("Back after a long time away on Log or Routine with nothing up, the app stays put")
    func longReturnNothingDue() async throws {
        try await Store(modelContainer: container).save(WeekPlan(order: [pull.id]))
        let places: [(AppSession) -> Void] = [{ $0.showLog() }, { $0.showWeek() }]
        for show in places {
            let session = session()
            show(session)
            let screen = session.screen
            await comeBack(session, after: Store.longAway)
            #expect(session.screen == screen)
            #expect(session.current.id == push.id)
        }
    }

    @Test("Back after a long time away, a workout in progress stays as it was")
    func longReturnInProgress() async {
        let session = session()
        session.start(on: push.id)
        await session.writesLanded()
        await comeBack(session, after: Store.longAway)
        #expect(session.current.id == push.id)
        #expect(session.workoutSession != nil)
    }

    @Test("Back after a long time away with text being edited, the app stays as it was")
    func longReturnEditing() async {
        let session = session()
        session.showLog()
        await comeBack(session, after: Store.longAway, editing: true)
        #expect(session.screen == .log)
        #expect(session.current.id == push.id)
    }
}
