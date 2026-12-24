import CoreGraphics
import Testing
@testable import DesignSystem

@Suite("A heart rate chart's line and sets")
struct HeartRateTraceTests {
    private let run = [CGPoint(x: 0, y: 0), CGPoint(x: 0.5, y: 1), CGPoint(x: 1, y: 0)]

    private func trace(_ marks: [(exercise: String, x: Double)]) -> HeartRateTrace {
        HeartRateTrace(
            runs: [run],
            highest: .init("160", at: run[1]),
            lowest: nil,
            marks: marks.enumerated().map { index, mark in
                .init(
                    id: index,
                    exercise: mark.exercise,
                    name: "",
                    set: "",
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

    @Test("A label stays centered on its point but within the sides")
    func labels() {
        #expect(HeartRateExtremes.leading(100, width: 20, in: 0 ... 200) == 90)
        #expect(HeartRateExtremes.leading(3, width: 20, in: 0 ... 200) == 0)
        #expect(HeartRateExtremes.leading(198, width: 20, in: 0 ... 200) == 180)
    }
}
