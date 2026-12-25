import CoreGraphics
import Testing
@testable import DesignSystem

/// Two exercises, the first with three sets, their rows' centers at 30 and 90 while shut.
@Suite("The heart rate's line down a finished workout's list")
struct HeartRateSideLineTests {
    private let trace = HeartRateSideTrace([
        .init(id: "a", level: 0.5, sets: [
            .init(index: 0, level: 0.3, dip: nil),
            .init(index: 1, level: 0.5, dip: 0.1),
            .init(index: 2, level: 0.7, dip: nil),
        ]),
        .init(id: "b", level: 0.8, sets: [.init(index: 0, level: 0.8, dip: nil)]),
    ])

    /// With `openness` of the first's sets showing: 140 points of them, a row each 44.
    private func line(openness: CGFloat) -> HeartRateSideLine {
        let shows = 140 * openness
        return HeartRateSideLine(trace, in: [
            "a": .init(
                center: 30,
                foot: 60 + shows,
                openness: openness,
                openedFoot: 200,
                sets: openness > 0 ? [0: 82, 1: 126, 2: 170] : [:],
            ),
            "b": .init(center: 90 + shows, foot: 120 + shows),
        ])
    }

    private func dots(_ line: HeartRateSideLine) -> [HeartRateSideLine.Point] {
        zip(line.points, line.dots).filter(\.1).map(\.0)
    }

    @Test("Shut, an exercise's dots are one, level with its row at its average")
    func shut() {
        let line = line(openness: 0)
        #expect(dots(line) == [
            .init(level: 0.5, y: 30), .init(level: 0.5, y: 30), .init(level: 0.5, y: 30),
            .init(level: 0.8, y: 90),
        ])
        #expect(line.points.first == .init(level: 0, y: 0))
        #expect(line.points.last == .init(level: 0, y: 120))
    }

    @Test("Open, each set's is level with its own row, and the line dips between two")
    func open() {
        let line = line(openness: 1)
        let dots = dots(line)
        #expect(dots.map(\.y) == [82, 126, 170, 230])
        for (dot, level) in zip(dots, [0.3, 0.5, 0.7, 0.8]) {
            #expect(abs(dot.level - level) < 0.0001)
        }
        let dip = line.points[2]
        #expect(!line.dots[2])
        #expect(dip.y == 104)
        #expect(abs(dip.level - 0.1) < 0.0001)
    }

    @Test("Opening, each dot is at its row or at the foot of what shows, in order, as many always")
    func opening() {
        let shut = line(openness: 0)
        for step in 1 ... 10 {
            let openness = CGFloat(step) / 10
            let line = line(openness: openness)
            #expect(line.dots == shut.dots)
            #expect(line.points.map(\.y) == line.points.map(\.y).sorted())
            let foot = 30 + 170 * openness
            for (dot, row) in zip(dots(line), [82.0, 126, 170]) {
                #expect(abs(dot.y - min(row, foot)) < 0.0001)
            }
        }
    }

    @Test(
        "An exercise with no heart rate has no dot, and the line ends at the last row all the same",
    )
    func none() {
        let line = HeartRateSideLine(HeartRateSideTrace([trace.exercises[1]]), in: [
            "b": .init(center: 30, foot: 60),
            "c": .init(center: 90, foot: 120),
        ])
        #expect(line.points == [
            .init(level: 0, y: 0), .init(level: 0.8, y: 30), .init(level: 0, y: 120),
        ])
    }
}
