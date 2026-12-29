import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

/// Back on the day the launch opened its workout.
extension AppSessionRoutineTests {
    @Test("Back the same day, the workout launch opened, untouched, stays")
    func sameDayKeeps() async throws {
        // Wednesday at 9 p.m.: Pull is up from tomorrow, and a launch now would open it.
        let session = try await newDayAfterLaunch(later: 12 * 3600) { _ in }
        #expect(session.current.id == push.id)
    }

    @Test("At a new day, a log open in the workout's place stays")
    func newDayKeepsLog() async throws {
        let log = UUID()
        let session = try await newDayAfterLaunch { $0.openLog(log) }
        #expect(session.current.id == push.id)
        #expect(session.logInPlace == log)
    }
}
