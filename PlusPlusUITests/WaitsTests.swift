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
        // Steps of 1/8 s add up exactly: the 17th read, asked before the deadline, answers at
        // it with a new frame, and the 18th, asked at the deadline, sees it move again.
        XCTAssertEqual(reads, 18, "It read on past the timeout, or stopped short of it")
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
        // The first read answers at 5 s; 16 more in steps of 1/8 s reach the deadline at 7 s.
        XCTAssertEqual(reads, 17, "It read on past the timeout, or stopped short of it")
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
        XCTAssertGreaterThanOrEqual(
            time.timeIntervalSinceReferenceDate,
            5 + 1,
            "The watch ended before its window had passed since the first read's answer",
        )
        // The second read answers at 5 1/8 s and starts the window; 8 more reach its end.
        XCTAssertEqual(reads, 10, "It read on past the window, or stopped short of it")
    }
}
