import Testing
@testable import Health

/// Which of the phone's workout sessions runs on, and which is ended, in any order iOS says so.
@Suite("Held sessions")
struct HeldSessionsTests {
    private final class Fake { }

    @Test(
        "Started, ended, started, and ended again before the first runs, each is ended as it runs",
    )
    func quickRestarts() {
        let (first, second, third) = (Fake(), Fake(), Fake())
        var held = HeldSessions<Fake>()
        held.take(first, isPaused: false)
        let endedFirst = held.letGo()
        held.take(second, isPaused: false)
        let endedSecond = held.letGo()
        held.take(third, isPaused: false)
        #expect(endedFirst === first)
        #expect(endedSecond === second)
        #expect(held.due(first) == .end)
        #expect(held.due(second) == .end)
        #expect(held.due(third) == nil)
        #expect(held.ending.count == 2)
    }

    @Test("One ended leaves the current one alone, and is let go of")
    func lateEnd() {
        let (first, second) = (Fake(), Fake())
        var held = HeldSessions<Fake>()
        held.take(first, isPaused: false)
        _ = held.letGo()
        held.take(second, isPaused: false)
        let wasFirstCurrent = held.lost(first)
        #expect(!wasFirstCurrent)
        #expect(held.ending.isEmpty)
        #expect(held.current === second)
        let wasSecondCurrent = held.lost(second)
        #expect(wasSecondCurrent)
        #expect(held.current == nil)
    }

    @Test("Paused before it runs, it is paused as it does")
    func pausedEarly() {
        let session = Fake()
        var held = HeldSessions<Fake>()
        held.take(session, isPaused: false)
        held.isPaused = true
        #expect(held.due(session) == .pause)
    }
}
