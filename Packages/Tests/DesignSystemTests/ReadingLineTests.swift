import CoreGraphics
import Testing
@testable import DesignSystem

@Suite("Which row a scrolling list is read at")
struct ReadingLineTests {
    typealias Row = (id: Int, place: ClosedRange<CGFloat>)

    /// Rows of `heights` from `top` down.
    private static func rows(_ heights: [CGFloat], from top: CGFloat = 400) -> [Row] {
        var y = top
        return heights.enumerated().map { index, height in
            defer { y += height }
            return (index, y ... y + height)
        }
    }

    /// The rows lit as the list goes from its top to its end, a point at a time.
    private static func read(_ rows: [Row], height: CGFloat = 700, by step: CGFloat = 1) -> [Int] {
        let end = (rows.last?.place.upperBound ?? 0) + 100
        let endY = max(end - height, 0)
        var read: [Int] = []
        var current: Int?
        for y in stride(from: 0, through: endY, by: step) {
            current = ReadingLine.row(
                in: rows,
                at: .init(y: y, endY: endY, height: height),
                current: current,
            )
            if let current, read.last != current {
                read.append(current)
            }
        }
        return read
    }

    @Test("Every row has its turn, in order, whatever their number and heights", arguments: [
        [90, 90, 90, 90, 90],
        Array(repeating: 90, count: 20),
        [280, 90, 280, 90],
        [90, 600, 90, 90],
        [900],
    ] as [[CGFloat]])
    func turns(heights: [CGFloat]) {
        #expect(Self.read(Self.rows(heights)) == Array(heights.indices))
    }

    @Test(
        "With only a little room to scroll, every row still has its turn",
        arguments: [12, 30, 90],
    )
    func shortScroll(room: CGFloat) {
        let rows = Self.rows([90, 90, 90])
        #expect(Self.read(rows, height: 770 - room, by: 0.25) == [0, 1, 2])
    }

    @Test("At rest at the top, past it, and with nothing to scroll, none is read")
    func atRest() {
        let rows = Self.rows([90, 90])
        for y: CGFloat in [-40, 0, 4] {
            #expect(ReadingLine.row(
                in: rows,
                at: .init(y: y, endY: 500, height: 700),
                current: 0,
            ) == nil)
        }
        #expect(ReadingLine.row(
            in: rows,
            at: .init(y: 20, endY: 0, height: 700),
            current: nil,
        ) == nil)
        #expect(ReadingLine.row(
            in: [Row](),
            at: .init(y: 20, endY: 100, height: 700),
            current: nil,
        ) == nil)
    }

    @Test("Past the end, as it bounces, the last stays read")
    func pastEnd() {
        #expect(ReadingLine.row(
            in: Self.rows([90, 90, 90]),
            at: .init(y: 540, endY: 500, height: 700),
            current: 1,
        ) == 2)
    }

    @Test("Resting on an edge, a point either way doesn't change which is read")
    func edge() {
        let rows = Self.rows([400, 400])
        func row(_ y: CGFloat, current: Int) -> Int? {
            ReadingLine.row(
                in: rows,
                at: .init(y: y, endY: 500, height: 700),
                current: current,
            )
        }
        // The line is at 800, the edge, halfway from 400 to 1200, which it goes from 8 to 500.
        for y: CGFloat in [253, 254, 255] {
            #expect(row(y, current: 0) == 0)
            #expect(row(y, current: 1) == 1)
        }
        #expect(row(264, current: 0) == 1)
        #expect(row(244, current: 1) == 0)
    }

    @Test("A row is scrolled to only as far as it takes, clear of what is pinned")
    func show() {
        func y(_ place: ClosedRange<CGFloat>, from: CGFloat) -> CGFloat? {
            ReadingLine.scroll(
                toShow: place,
                from: .init(y: from, endY: 900, height: 600),
                covered: 100,
            )
        }
        #expect(y(500 ... 600, from: 300) == nil)
        #expect(y(850 ... 950, from: 300) == 350, "Below: its foot comes to the bottom")
        #expect(y(350 ... 450, from: 300) == 250, "Under the chart: its top comes to its foot")
        #expect(y(500 ... 1200, from: 0) == 400, "Too tall: from its top")
        #expect(y(1450 ... 1550, from: 300) == 900, "No farther than the list goes")
        #expect(y(20 ... 80, from: 300) == 0)
    }
}
