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

    @Test("Reading it: the line's own height at the finger, off either end too")
    func reading() {
        let trace = HeartRateTrace(
            runs: [
                [CGPoint(x: 0.1, y: 0), CGPoint(x: 0.3, y: 1)],
                [CGPoint(x: 0.7, y: 0.5), CGPoint(x: 0.9, y: 0.5)],
            ],
            lines: [],
            figures: [],
            range: 100 ... 160,
            spoken: "",
        )
        func read(_ x: Double) -> Int? {
            trace.place(at: x).map(trace.beats)
        }
        #expect(read(0.2) == 130)
        #expect(read(-1) == 100)
        #expect(read(2) == 130)
        #expect(read(0.45) == 160, "In a gap, the nearer end of the line")
        #expect(HeartRateTrace(runs: [], lines: [], figures: [], spoken: "").place(at: 0) == nil)
    }

    @Test("A set's stretch keeps to the line, with its corners, and parts at a gap")
    func stretch() {
        let trace = HeartRateTrace(
            runs: [run, [CGPoint(x: 2, y: 0), CGPoint(x: 3, y: 1)]],
            lines: [],
            figures: [],
            spoken: "",
        )
        #expect(trace.stretch(from: 0.25, to: 2.5) == [
            [CGPoint(x: 0.25, y: 0.5), CGPoint(x: 0.5, y: 1), CGPoint(x: 1, y: 0)],
            [CGPoint(x: 2, y: 0), CGPoint(x: 2.5, y: 0.5)],
        ])
        #expect(trace.stretch(from: 1.2, to: 1.8).isEmpty, "All of it in a gap")
    }

    @Test("A short set is widened to be seen, and never over the set beside it")
    func widened() {
        let sets = [0.5 ... 0.5, 0.51 ... 0.6, 0.98 ... 0.98]
        let wide = FinishedChartMetrics.widened(sets, to: 0.04)
        #expect(abs(wide[0].lowerBound - 0.48) < 1e-9)
        #expect(abs(wide[0].upperBound - 0.505) < 1e-9, "Halfway to the next")
        #expect(wide[1] == sets[1], "Long enough as it is")
        #expect(abs(wide[2].upperBound - 0.99) < 1e-9, "Kept off the chart's end")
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
