import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

/// A phone app relaunched after a finish the Watch never heard: its answer waits for the log,
/// which alone tells a finish from a discard, and the wrist still gets its finished page.
extension LinkBothEndsTests {
    @Test("Finished out of reach, then relaunched: the wrist's finished page once the log is in")
    func finishPageAfterRelaunch() async throws {
        var link = try await start()
        try logOnPhone()
        #expect(await eventually { agree() })
        wire.cut()
        #expect(await eventually { !link.isConnected })
        session.finish(at: .now)
        await session.workoutSessionWritesLanded()
        wire.quitPhone()

        // A launch with no week plan: the link is up before the log is read.
        let relaunched = fixture.launched(health, workout: workout)
        #expect(relaunched.log == nil)
        link = PhoneLink(session: relaunched, mirror: wire.phoneMirror, defaults: fixture.defaults)
        wire.connect()
        try await Task.sleep(for: .milliseconds(500))
        #expect(watch.ended == nil, "answered before the log was read")

        await relaunched.refreshLog()
        #expect(await eventually { watch.live == nil })
        #expect(watch.ended?.finished == true)
        #expect(watch.ended?.sets == 1)
        _ = link
    }
}
