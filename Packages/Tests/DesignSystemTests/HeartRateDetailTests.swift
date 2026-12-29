import Foundation
import Testing
@testable import DesignSystem

@Suite("A heart rate drawn as finely as there is room for")
struct HeartRateDetailTests {
    /// An hour read every five seconds, up and down at each one, with a peak a third of the way.
    private let points = (0 ... 720).map { index in
        CGPoint(
            x: Double(index) / 720,
            y: index == 240 ? 1 : 0.4 + (index.isMultiple(of: 2) ? 0.1 : -0.1),
        )
    }

    private var detail: HeartRateDetail {
        HeartRateDetail([points], through: [points[240].x])
    }

    /// How far up and down the line goes from one reading to the next, away from the peak.
    private func unevenness(_ window: ChartWindow) -> Double {
        let line = detail.drawn(in: window).joined().map(\.y).suffix(20)
        return zip(line, line.dropFirst()).map { abs($0 - $1) }.max() ?? 0
    }

    @Test("All of it is smooth, and a minute of it is the readings themselves")
    func smooths() throws {
        #expect(unevenness(.whole) < 0.05)
        let minute = ChartWindow(0.5 ... 0.5 + 1.0 / 60)
        let run = try #require(detail.drawn(in: minute).first)
        #expect((12 ... 15).contains(run.count))
        #expect(unevenness(minute) > 0.18)
    }

    @Test("It goes through its peak at any zoom, and never over it")
    func peak() {
        for width in [1, 0.5, 0.1, 0.02] {
            let line = detail.drawn(in: ChartWindow(0.33 - 0.33 * width ... 0.33 + 0.67 * width))
            #expect(abs((line.joined().map(\.y).max() ?? 0) - 1) < 0.000_001)
        }
    }

    @Test("Its shape changes by degrees as it zooms")
    func continuous() throws {
        var last: CGFloat?
        for step in 0 ... 400 {
            let width = pow(0.99, Double(step))
            let window = ChartWindow(0.5 - width / 2 ... 0.5 + width / 2)
            let run = try #require(detail.drawn(in: window).first)
            let middle = try #require(HeartRateTrace.place(on: run, nearest: 0.5)).y
            if let last {
                #expect(abs(middle - last) < 0.01)
            }
            last = middle
        }
    }

    @Test("Of a broken line, it draws the runs in the window, each past its edges by a reading")
    func runs() {
        let detail = HeartRateDetail(
            [Array(points[0 ... 100]), Array(points[300 ... 720])],
            through: [],
        )
        #expect(detail.drawn(in: .whole).count == 2)
        #expect(detail.drawn(in: ChartWindow(0.2 ... 0.3)).isEmpty)
        let run = detail.drawn(in: ChartWindow(0.05 ... 0.1)).first ?? []
        #expect(run.first.map { $0.x <= 0 } == true)
        #expect(run.last.map { $0.x >= 1 } == true)
        #expect(run.count < 42)
    }
}
