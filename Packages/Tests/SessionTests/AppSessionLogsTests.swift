import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

@Suite("A workout's logs, opened from its menu")
struct AppSessionLogsTests {
    private let workout = Workout(name: "Push")

    private func done(_ name: String, daysAgo: Int, of id: Workout.ID) -> WorkoutSession {
        let start = Date(timeIntervalSinceReferenceDate: 800_000_000 - Double(daysAgo) * 86400)
        return WorkoutSession(
            workoutID: id,
            workoutName: name,
            startedAt: start,
            endedAt: start.addingTimeInterval(2400),
        )
    }

    private func session(_ log: [WorkoutSession]) -> AppSession {
        let session = AppSession(workout: workout, store: nil, namer: .muscleGroupsOnly)
        session.log = WorkoutLog(workoutSessions: log)
        return session
    }

    @Test("They are its own, under any name it had, newest first, without the one showing")
    func own() {
        let before = done("Old name", daysAgo: 9, of: workout.id)
        let latest = done("Push", daysAgo: 1, of: workout.id)
        let session = session([before, done("Push", daysAgo: 2, of: UUID()), latest])
        #expect(session.logs(of: workout.id).map(\.id) == [latest.id, before.id])
        #expect(session.logs(of: workout.id, besides: latest.id).map(\.id) == [before.id])
        #expect(session.logs(of: UUID()).isEmpty)
    }

    @Test("A workout done many times lists its newest, as many with one of them showing")
    func many() {
        let all = (0 ..< 20).map { done("Push", daysAgo: $0, of: workout.id) }
        let session = session(all.shuffled())
        let ids = all.map(\.id)
        let count = AppSession.listedLogs
        #expect(session.logs(of: workout.id).map(\.id) == Array(ids.prefix(count)))
        #expect(session.logs(of: workout.id, besides: ids[0]).map(\.id)
            == Array(ids.dropFirst().prefix(count)))
        #expect(session.logs(of: workout.id, besides: ids[15]).map(\.id)
            == Array(ids.prefix(count)))
    }

    @Test(
        "One opened takes the workout's place, wherever that was opened, and back returns to it",
        arguments: [AppSession.Screen.workout, .pushedWorkout, .routineWorkout],
    )
    func inPlace(of screen: AppSession.Screen) async {
        let logs = [1, 2].map { done("Push", daysAgo: $0, of: workout.id) }
        let session = session(logs)
        session.screen = screen
        session.openLog(logs[0].id)
        #expect(session.logInPlace == logs[0].id)
        #expect(session.isDrawerLocked, "the edge swipe would open the drawer, not go back")
        // Another from there, then back: to the workout, not through each.
        session.openLog(logs[1].id)
        #expect(session.logInPlace == logs[1].id)
        session.closeLog()
        #expect(session.logInPlace == nil)
        #expect(session.screen == screen)
        #expect(!session.isDrawerLocked)

        session.openLog(logs[0].id)
        await session.editWorkout(of: logs[0], weightUnit: .pounds)
        #expect(session.logInPlace == nil)
        #expect(session.screen == screen, "the workout opened again over itself")
    }

    @Test("From a page in Log another takes its place there, and back goes to Log")
    func fromLog() {
        let logs = [1, 2].map { done("Push", daysAgo: $0, of: workout.id) }
        let session = session(logs)
        session.showLog()
        session.openWorkoutSession(logs[0].id)
        session.openLog(logs[1].id)
        #expect(session.screen == .workoutSession(logs[1].id))
        #expect(session.logInPlace == nil)
        session.popWorkoutSession()
        #expect(session.screen == .log)
    }

    @Test("A workout started meanwhile, as on the Watch, shows instead, and none opens over it")
    func started() {
        let log = done("Push", daysAgo: 1, of: workout.id)
        let session = session([log])
        session.openLog(log.id)
        session.change(.save(WorkoutSession(
            workoutID: workout.id,
            workoutName: "Push",
            startedAt: .now,
        )))
        #expect(session.logInPlace == nil)
        session.openLog(log.id)
        #expect(session.logInPlace == nil)
    }
}
