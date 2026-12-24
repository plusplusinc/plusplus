import CoreGraphics
import Testing
@testable import DesignSystem

@Suite("A heart rate chart's line and sets")
struct HeartRateTraceTests {
    private let run = [CGPoint(x: 0, y: 0), CGPoint(x: 0.5, y: 1), CGPoint(x: 1, y: 0)]

    private func trace(_ marks: [(exercise: String, x: Double)]) -> HeartRateTrace {
        HeartRateTrace(
            runs: [run],
            highest: "160",
            lowest: nil,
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
            highest: "160",
            lowest: "90",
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

    @Test("The highest reading is over what reaches highest: a bare peak, or a dot near its height")
    func highest() {
        let line = [
            CGPoint(x: 0, y: 0), CGPoint(x: 0.3, y: 1), CGPoint(x: 0.5, y: 0.2),
            CGPoint(x: 0.7, y: 0.97), CGPoint(x: 1, y: 0.1),
        ]
        #expect(drawn(line, []).highest == line[1])
        #expect(drawn(line, []).lowest == line[0])
        // Its center is lower than the bare peak, its top higher.
        #expect(drawn(line, [line[3]]).highest == line[3])
        #expect(drawn(line, [line[1], line[3]]).highest == line[1])
    }

    @Test("A label stays centered on its point but within the sides")
    func labels() {
        #expect(HeartRateExtremes.leading(100, width: 20, in: 0 ... 200) == 90)
        #expect(HeartRateExtremes.leading(3, width: 20, in: 0 ... 200) == 0)
        #expect(HeartRateExtremes.leading(198, width: 20, in: 0 ... 200) == 180)
    }
}
