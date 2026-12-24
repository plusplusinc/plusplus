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
            detail: "",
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
            exercises: [],
            spoken: "",
        )
    }

    @Test("A finger picks the nearest set, off either end too, or the nearest of one exercise's")
    func nearest() {
        let trace = trace([("a", 0.1), ("b", 0.4), ("a", 0.8)])
        #expect(trace.mark(nearest: 0.2)?.id == 0)
        #expect(trace.mark(nearest: 0.3)?.id == 1)
        #expect(trace.mark(nearest: -1)?.id == 0)
        #expect(trace.mark(nearest: 2)?.id == 2)
        #expect(trace.mark(nearest: 0.25)?.id == 0, "The earlier of two as near")
        #expect(trace.mark(nearest: 0.4, of: "a")?.id == 0)
        #expect(self.trace([]).mark(nearest: 0.5) == nil)
    }

    @Test("A stretch of the line is cut where it starts and ends, and skips its breaks")
    func stretches() {
        #expect(HeartRateTrace.runs([run], in: [0.25 ... 0.75]) == [[
            CGPoint(x: 0.25, y: 0.5), CGPoint(x: 0.5, y: 1), CGPoint(x: 0.75, y: 0.5),
        ]])
        let broken = [
            [CGPoint(x: 0, y: 0), CGPoint(x: 0.2, y: 0)],
            [CGPoint(x: 0.6, y: 0), CGPoint(x: 1, y: 0)],
        ]
        #expect(HeartRateTrace.runs(broken, in: [0.1 ... 0.7]).map { $0.map(\.x) }
            == [[0.1, 0.2], [0.6, 0.7]])
        #expect(HeartRateTrace.runs(broken, in: [0.3 ... 0.5]).isEmpty)
    }

    /// A line up to a sharp peak and down again, twice, with a set logged at each of `marks`.
    private func drawn(_ line: [CGPoint], _ marks: [CGPoint]) -> HeartRateDrawn {
        let trace = HeartRateTrace(
            runs: [line],
            lines: [],
            detail: "",
            marks: marks.enumerated().map {
                .init(id: $0, exercise: "", name: "", detail: "", spoken: "", at: $1)
            },
            exercises: [],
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
