import Testing
@testable import DesignSystem

@Suite("Heart's beat")
struct HeartPaceTests {
    private let start = ContinuousClock().now

    @Test("It beats as often as the heart rate says", arguments: [60, 95, 124, 190])
    func rate(_ rate: Int) {
        var beat = start
        for _ in 0 ..< rate {
            beat = HeartPace(rate).next(after: beat, now: beat)
        }
        let minute = beat - start
        #expect(abs(minute / .seconds(1) - 60) < 0.001)
    }

    @Test("A new rate waits for the beat it is due, and after a pause it beats at once, not twice")
    func change() {
        let soon = start + .milliseconds(100)
        #expect(HeartPace(120).next(after: start, now: soon) == start + .milliseconds(500))
        let later = start + .seconds(30)
        #expect(HeartPace(120).next(after: start, now: later) == later)
        #expect(HeartPace(120).next(after: nil, now: later) == later)
    }
}
