import Foundation
import Testing
@testable import WorkoutStore

@Suite("The round heart rates lined across a chart")
struct HeartRateScaleTests {
    @Test("Two or three lines at the smallest round step that fits", arguments: [
        // A usual workout.
        (96.0 ... 162.0, [120, 150]),
        (100 ... 161, [120, 150]),
        // Starting right on a line, and ending on one.
        (100 ... 150, [100, 120, 140]),
        (100 ... 160, [120, 150]),
        // Wide, and wider than any heart rate goes.
        (60 ... 190, [80, 120, 160]),
        (50 ... 200, [100, 200]),
    ] as [(ClosedRange<Double>, [Int])])
    func lines(drawn: ClosedRange<Double>, lines: [Int]) {
        let scale = HeartRateScale(drawn)
        #expect(scale.lines == lines)
        #expect(scale.range == drawn)
    }

    @Test("However wide, two or three lines, all inside it")
    func always() {
        for low in stride(from: 30.0, through: 200, by: 0.5) {
            for high in stride(from: low + 60, through: 300, by: 3.5) {
                let scale = HeartRateScale(low ... high)
                #expect((2 ... 3).contains(scale.lines.count), "\(low) to \(high)")
                #expect(scale.lines.allSatisfy { scale.range.contains(Double($0)) })
            }
        }
    }
}
