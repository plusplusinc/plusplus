import Foundation
import Testing
@testable import DesignSystem

/// When a rest's countdown draws, from plain dates.
@Suite("Rest schedule")
struct RestScheduleTests {
    @Test("A countdown draws once more just past its end, so it never stays on 0:01")
    func drawnPastEnd() throws {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        let ends = start.addingTimeInterval(2.5)
        let entries = Array(IteratorSequence(
            RestSchedule(ends: ends, isPaused: false).entries(from: start, mode: .normal),
        ))
        #expect(entries.dropLast().last == ends)
        let last = try #require(entries.last)
        #expect(last > ends && last < ends.addingTimeInterval(0.1))
        #expect(entries == entries.sorted())
    }
}
