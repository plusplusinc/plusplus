import Foundation
import Health
import Testing
@testable import Session
@testable import WorkoutStore

/// A phone and a Watch a wire version apart, as between the two installs of an update: neither
/// reads the other (`LinkMessage.version`), and what the wrist did meanwhile is not lost.
extension LinkBothEndsTests {
    @Test("A set logged on a Watch a wire version behind is held, and lands once it is updated")
    func watchBehind() async throws {
        let link = try await start()
        wire.watchIsBehind.withLock { $0 = true }
        let first = try #require(watch.live?.currentSet)
        watch.tap(.log(first))
        // Sent, and sent again on the timer: the phone reads neither.
        try await resend()
        try await resendWaits()
        #expect(session.workoutSession?.sets.isEmpty == true)
        #expect(watch.linked?.pending.count == 1)
        let wrist = try #require(watch.live?.workoutSession.sets.map(\.loggedAt))
        #expect(wrist.count == 1)

        wire.watchIsBehind.withLock { $0 = false }
        try await resend()
        #expect(await eventually { agree() })
        #expect(session.workoutSession?.sets.map(\.planned) == [first])
        #expect(session.workoutSession?.sets.map(\.loggedAt) == wrist)
        _ = link
    }
}
