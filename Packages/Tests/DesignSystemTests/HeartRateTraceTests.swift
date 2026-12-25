import CoreGraphics
import Testing
@testable import DesignSystem

@Suite("A heart rate chart's line and sets")
struct HeartRateTraceTests {
    private let run = [CGPoint(x: 0, y: 0), CGPoint(x: 0.5, y: 1), CGPoint(x: 1, y: 0)]

    private func trace(_ marks: [(exercise: String, x: Double)]) -> HeartRateTrace {
        HeartRateTrace(
            runs: [run],
            lines: [],
            figures: [],
            marks: marks.enumerated().map { index, mark in
                .init(
                    id: index,
                    exercise: mark.exercise,
                    name: "",
                    detail: "",
                    spoken: "",
                    at: CGPoint(x: mark.x, y: 0),
                )
            },
            spoken: "",
        )
    }

    @Test("Reading it: the line's own height at the finger, off either end too, and whose it is")
    func reading() {
        let trace = HeartRateTrace(
            runs: [
                [CGPoint(x: 0.1, y: 0), CGPoint(x: 0.3, y: 1)],
                [CGPoint(x: 0.7, y: 0.5), CGPoint(x: 0.9, y: 0.5)],
            ],
            lines: [],
            figures: [],
            marks: [],
            times: [
                .init(exercise: "Row", set: "set 1", start: 0),
                .init(exercise: "Row", set: "set 2", start: 0.25),
                .init(exercise: "Curl", set: "set 1", start: 0.6),
            ],
            range: 100 ... 160,
            spoken: "",
        )
        func read(_ x: Double) -> [Int] {
            trace.reading(at: x).map { [$0.beats, $0.time] } ?? []
        }
        #expect(read(0.2) == [130, 0])
        #expect(read(0.25) == [145, 1], "A set's time starts where it does")
        #expect(read(-1) == [100, 0])
        #expect(read(2) == [130, 2])
        #expect(read(0.45) == [160, 1], "In a gap, the nearer end of the line")
        #expect(self.trace([]).reading(at: 0.5) == nil, "No sets to name")
    }

    @Test("A finger picks the nearest set, off either end too")
    func nearest() {
        let trace = trace([("a", 0.1), ("b", 0.4), ("a", 0.8)])
        #expect(trace.marks.mark(nearest: 0.2)?.id == 0)
        #expect(trace.marks.mark(nearest: 0.3)?.id == 1)
        #expect(trace.marks.mark(nearest: -1)?.id == 0)
        #expect(trace.marks.mark(nearest: 2)?.id == 2)
        #expect(trace.marks.mark(nearest: 0.25)?.id == 0, "The earlier of two as near")
        #expect(self.trace([]).marks.mark(nearest: 0.5) == nil)
    }

    /// A line up to a sharp peak and down again, twice, with a set logged at each of `marks`.
    private func drawn(_ line: [CGPoint], _ marks: [CGPoint]) -> HeartRateDrawn {
        let trace = HeartRateTrace(
            runs: [line],
            lines: [],
            figures: [],
            marks: marks.enumerated().map {
                .init(id: $0, exercise: "", name: "", detail: "", spoken: "", at: $1)
            },
            spoken: "",
        )
        return HeartRateDrawn(trace, width: 370)
    }

    @Test("A dot over all but the tip of a peak goes on it, and one apart from it stays")
    func dotsOnPeaks() {
        let line = [
            CGPoint(x: 0, y: 0), CGPoint(x: 0.5, y: 1), CGPoint(x: 0.51, y: 0.9), CGPoint(
                x: 1,
                y: 0.1,
            ),
        ]
        #expect(drawn(line, [line[2]]).dots[0] == line[1])
        let away = CGPoint(x: 0.6, y: 0.8)
        #expect(drawn(line, [away]).dots[0] == away)
    }

    @Test("Numbers that would touch leave the outer two, and two always stay")
    func numbers() {
        let numbered = { HeartRateGrid.numbered($0, height: $1, digit: 12) }
        #expect(numbered([0.1, 0.4, 0.7], 56) == [0, 1, 2])
        #expect(numbered([0.1, 0.3, 0.5], 56) == [0, 2])
        #expect(numbered([0.4, 0.5], 56) == [0, 1])
        #expect(numbered([], 56).isEmpty)
    }
}
