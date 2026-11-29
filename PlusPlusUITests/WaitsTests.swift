import XCTest

/// The loops in `Waits.swift` (`settling`, `reading`, `watching`) over made-up reads and a
/// made-up clock, so a slow accessibility query is a number and no app launches.
///
/// `nonisolated` because XCTestCase's initializers are; the loops run on the main actor.
final nonisolated class WaitsTests: XCTestCase {
    /// On a slow runner the first frame read took 5.3 s, past a 2 s timeout counted from the
    /// call, and the wait gave up with no second read to compare (GitHub run 40232167147).
    @MainActor
    func testSettlesAfterAFirstReadSlowerThanTheTimeout() {
        var time = Date(timeIntervalSinceReferenceDate: 0)
        var reads = 0
        func read() -> CGRect {
            reads += 1
            time += reads == 1 ? 5 : 0.125
            return CGRect(x: 0, y: 100, width: 50, height: 44)
        }
        XCTAssertTrue(
            settling(read(), still: 0.25, within: 2, now: { time }),
            "A still frame read as moving after one slow read",
        )
    }

    @MainActor
    func testKeepsMovingWhileTheFrameChanges() {
        var time = Date(timeIntervalSinceReferenceDate: 0)
        var reads = 0
        func read() -> CGRect {
            reads += 1
            time += 0.125
            return CGRect(x: 0, y: CGFloat(reads), width: 50, height: 44)
        }
        XCTAssertFalse(
            settling(read(), still: 0.25, within: 2, now: { time }),
            "A frame that kept changing read as settled",
        )
        // The first read answers at 1/8 s, so the deadline is 2 1/8 s; the wait ends on the first
        // read asked at it, one 1/8 s step.
        assertEnded(at: time, from: 2.125, within: 0.125)
    }

    /// A read asked just before the deadline that answers a second past it, the first to see the
    /// frame stop, used to end the wait with no read to confirm it.
    @MainActor
    func testSettlesWhenASlowReadPastTheDeadlineFirstSeesTheFrameStop() {
        var time = Date(timeIntervalSinceReferenceDate: 0)
        var reads = 0
        func read() -> CGRect {
            reads += 1
            // The first answers at 1/8 s, so the deadline is at 2 1/8 s; the 16th is asked at
            // 1 7/8 s and answers at 2 7/8 s.
            time += reads == 16 ? 1 : 0.125
            return CGRect(x: 0, y: CGFloat(min(reads, 16)), width: 50, height: 44)
        }
        XCTAssertTrue(
            settling(read(), still: 0.25, within: 2, now: { time }),
            "A frame that stopped read as moving when a slow read first saw it stop",
        )
    }

    @MainActor
    func testReadsTheExpectedValueAfterAFirstReadSlowerThanTheTimeout() {
        var time = Date(timeIntervalSinceReferenceDate: 0)
        var reads = 0
        func read() -> String {
            reads += 1
            time += reads == 1 ? 5 : 0.125
            return reads == 1 ? "Old" : "New"
        }
        XCTAssertEqual(
            reading(read(), becoming: "New", within: 2, now: { time }),
            "New",
            "The wait ended on the slow first read's stale value",
        )
    }

    @MainActor
    func testReadingGivesUpAfterTheTimeout() {
        var time = Date(timeIntervalSinceReferenceDate: 0)
        var reads = 0
        func read() -> String {
            reads += 1
            time += reads == 1 ? 5 : 0.125
            return "Old"
        }
        XCTAssertEqual(reading(read(), becoming: "New", within: 2, now: { time }), "Old")
        // The first read answers at 5 s, so the deadline is 7 s.
        assertEnded(at: time, from: 7, within: 0.125)
    }

    /// A slow read asked before the deadline doesn't get the last word: its answer is as stale as
    /// a slow first read's.
    @MainActor
    func testReadsAgainAfterASlowReadThatEndsPastTheDeadline() {
        var time = Date(timeIntervalSinceReferenceDate: 0)
        var reads = 0
        func read() -> String {
            reads += 1
            time += reads == 2 ? 5 : 0.125
            return reads < 3 ? "Old" : "New"
        }
        XCTAssertEqual(
            reading(read(), becoming: "New", within: 2, now: { time }),
            "New",
            "The wait ended on a slow read asked before the deadline",
        )
    }

    /// The keyboard checks' "nothing moved" watch: a slow first read must not shorten the window
    /// its frames are compared across, so a pass means the frames were watched for all of it.
    @MainActor
    func testWatchComparesAcrossItsWholeWindowAfterASlowFirstRead() {
        var time = Date(timeIntervalSinceReferenceDate: 0)
        var reads = 0
        let still = CGRect(x: 0, y: 100, width: 50, height: 44)
        func read() -> CGRect {
            reads += 1
            time += reads == 1 ? 5 : 0.125
            return still
        }
        XCTAssertEqual(watching(read(), for: 1, now: { time }), still)
        // The first read answers at 5 s, so the window runs to 6 s at least; the second read,
        // at 5 1/8 s, starts it, and reads go on to one asked at its end.
        assertEnded(at: time, from: 6, within: 0.25)
    }

    /// The watch's first comparing read is the one a deadline counted from the call would end
    /// on: with it slower than the window, a frame that moves near the window's end must still
    /// be seen.
    @MainActor
    func testWatchSeesAMoveLateInItsWindowAfterASlowFirstComparingRead() {
        var time = Date(timeIntervalSinceReferenceDate: 0)
        var reads = 0
        let still = CGRect(x: 0, y: 100, width: 50, height: 44)
        let moved = CGRect(x: 0, y: 60, width: 50, height: 44)
        func read() -> CGRect {
            reads += 1
            // The second read answers at 5 1/8 s, so the window runs to 6 1/8 s; the tenth is
            // asked at 6 s.
            time += reads == 2 ? 5 : 0.125
            return reads < 10 ? still : moved
        }
        XCTAssertEqual(
            watching(read(), for: 1, now: { time }),
            moved,
            "The watch ended before its window did, and missed a frame that moved in it",
        )
    }

    /// The made-up clock's time when the wait returned: from its deadline to `slack` past it,
    /// a read's step or two, so it neither gave up early nor read on.
    private func assertEnded(
        at time: Date,
        from deadline: TimeInterval,
        within slack: TimeInterval,
        line: UInt = #line,
    ) {
        let ended = time.timeIntervalSinceReferenceDate
        XCTAssertTrue(
            (deadline ... deadline + slack).contains(ended),
            "It ended at \(ended) s, not from \(deadline) s to \(deadline + slack) s",
            line: line,
        )
    }
}
