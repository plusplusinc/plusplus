import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

extension AppSessionUpcomingTests {
    @Test("A tap closes a log open in the place of the workout up")
    func tapClosesLog() async {
        let session = await session()
        await read(session)
        await session.open(push.id, weightUnit: .pounds)
        session.openLog(UUID())
        #expect(session.logInPlace != nil)
        await session.openWorkoutUp()
        #expect(session.logInPlace == nil)
        #expect(session.current.id == push.id)
        #expect(session.screen == .pushedWorkout)
    }
}
