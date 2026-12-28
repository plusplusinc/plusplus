import CoreGraphics
import Testing
@testable import DesignSystem

@Suite("Where a finished workout's list goes as a row opens")
struct FinishedPlacesTests {
    /// Rows of 64, 276 open, under a title of 100 and a chart of 160, in 610 of room.
    private func places(_ count: Int) -> FinishedPlaces {
        FinishedPlaces(
            rows: (0 ..< count).map { _ in .init(closed: 64, open: 276) },
            visible: 610,
            header: 100,
            chart: 160,
            end: 16,
        )
    }

    /// Where the top of `row` is from the bar down, with `open` open.
    private func top(_ row: Int, open: Int, at scrolled: CGFloat) -> CGFloat {
        260 + CGFloat(row) * 64 + (open < row ? 212 : 0) - scrolled
    }

    @Test("A tapped row stays where it is, whether the open one is over it or under it")
    func stays() {
        let places = places(20)
        let below = places.scrolled(opening: 8, closing: 5, from: 700, isPinned: true)
        #expect(top(8, open: 8, at: below) == top(8, open: 5, at: 700))
        let above = places.scrolled(opening: 9, closing: 12, from: 600, isPinned: true)
        #expect(above == 600)
    }

    @Test("One left partly under the key or the chart is brought just whole, cutting none over it")
    func whole() {
        let places = places(20)
        let low = places.scrolled(opening: 12, closing: 15, from: 500, isPinned: true)
        // 610 would have it just whole, and the tenth row half under the chart.
        #expect(top(12, open: 12, at: low) + 276 == 564)
        #expect(top(10, open: 12, at: low) == 160)
        let high = places.scrolled(opening: 6, closing: 8, from: 520, isPinned: true)
        #expect(top(6, open: 6, at: high) == 160)
        let loose = places.scrolled(opening: 6, closing: 8, from: 520, isPinned: false)
        #expect(loose == 520, "With the chart scrolled away, it was whole")
    }

    @Test("It never scrolls past the list's end, nor back to a title already gone")
    func ends() {
        let places = places(6)
        for open in 0 ..< 6 {
            for row in 0 ..< 6 where row != open {
                for scrolled in stride(from: CGFloat(0), through: 278, by: 1) {
                    let to = places.scrolled(
                        opening: row,
                        closing: open,
                        from: scrolled,
                        isPinned: true,
                    )
                    #expect(to >= min(scrolled, 100))
                    #expect(to <= places.height(opening: row) - 610)
                    #expect(top(row, open: row, at: to) + 276 <= 610)
                }
            }
        }
    }

    @Test("A title left mostly gone goes the rest of the way, where there is the room")
    func title() {
        let places = places(20)
        // 10 less than its room.
        #expect(places.scrolled(opening: 1, closing: 5, from: 0, isPinned: true) == 0)
        // 54 more than its room.
        #expect(places.scrolled(opening: 2, closing: 5, from: 0, isPinned: true) == 100)
    }

    @Test("An open row taller than its room doesn't fit")
    func tooTall() {
        var places = places(3)
        #expect(places.fits)
        places.visible = 160 + 276 + 15
        #expect(!places.fits)
        places.rows = places.rows.map { .init(closed: $0.closed, open: $0.open, opens: false) }
        #expect(places.fits, "None of them opens")
    }

    @Test("After Finish the rows start where the workout had them and the chart under the bar")
    func arrival() {
        func placing(_ part: FinishedPart, _ progress: CGFloat, chart: Bool) -> FinishedPlacing {
            FinishedPlacing(
                part,
                header: 100,
                chart: 164,
                hasChart: chart,
                isPinned: true,
                moved: 0,
                arrival: .init(from: 220, progress: progress),
            )
        }
        #expect(placing(.list, 0, chart: false).place(laidOutAt: 164) == 220)
        #expect(placing(.chart, 0, chart: false).place(laidOutAt: 0) == -164)
        var halfway = placing(.list, 0.5, chart: true)
        halfway.charted = 0.5
        #expect(halfway.place(laidOutAt: 164) == 192, "Straight from one to the other")
        #expect(placing(.list, 1, chart: true).place(laidOutAt: 164) == 164)
        #expect(placing(.chart, 1, chart: true).place(laidOutAt: 0) == 0)
        #expect(placing(.chart, 1, chart: true).place(laidOutAt: -600) == 0, "Held as it scrolls")
        #expect(placing(.list, 1, chart: true).place(laidOutAt: -436) == -436, "As it is laid out")
        #expect(placing(.list, 1, chart: false).place(laidOutAt: 164) == 0, "No heart rate")
    }
}
