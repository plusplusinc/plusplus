import CoreGraphics
import Testing
@testable import DesignSystem

@Suite("Where a finished workout's list goes as it scrolls")
struct FinishedPlacesTests {
    private func places(
        _ count: Int,
        room: CGFloat = 450,
        header: CGFloat = 100,
        undone: Set<Int> = [],
    ) -> FinishedPlaces {
        FinishedPlaces(
            rows: (0 ..< count).map { .init(closed: 64, open: 276, opens: !undone.contains($0)) },
            room: room,
            header: header,
        )
    }

    @Test("The next opens a little past halfway, and goes back only a little past it the other way")
    func opens() {
        let places = places(5)
        let step = places.length / 4
        #expect(step == FinishedPlaces.step)
        #expect(places.opened(at: 0, from: 0) == 0, "Under the title")
        #expect(places.opened(at: 100 + 0.59 * step, from: 0) == 0)
        #expect(places.opened(at: 100 + 0.61 * step, from: 0) == 1)
        #expect(places.opened(at: 100 + 0.41 * step, from: 1) == 1)
        #expect(places.opened(at: 100 + 0.39 * step, from: 1) == 0)
        #expect(places.opened(at: 5000, from: 1) == 4, "Thrown past its end")
        #expect(places.opened(at: 100, from: nil) == 0)
    }

    @Test("One with nothing done is passed over")
    func undone() {
        let places = places(4, undone: [0, 2])
        #expect(places.opened(at: 0, from: nil) == 1)
        #expect(places.opened(at: 100 + places.length, from: 1) == 3)
        #expect(self.places(2, undone: [0, 1]).opened(at: 300, from: nil) == nil)
    }

    @Test("A tapped row is where the scroll would have opened it, and the first leaves the title")
    func tapped() {
        let places = places(20)
        for row in places.rows.indices.dropFirst() {
            let scrolled = places.scrolled(opening: row, from: 0)
            #expect(places.opened(at: scrolled, from: row) == row)
        }
        #expect(places.scrolled(opening: 0, from: 40) == 40)
        #expect(places.scrolled(opening: 0, from: 900) == 100)
    }

    @Test("The open row is whole wherever it is come to, and the ends are reached", arguments: [
        1, 3, 5, 12, 30,
    ])
    func whole(count: Int) throws {
        let places = places(count)
        #expect(places.fits)
        var open: Int? = 0
        for scrolled in stride(from: CGFloat(0), through: 100 + places.length, by: 3) {
            open = places.opened(at: scrolled, from: open)
            let row = try #require(open)
            let top = CGFloat(row) * 64 - places.lift(opening: row, at: scrolled)
            #expect(top >= 0 && top + 276 <= places.room, "\(row) at \(scrolled)")
        }
        #expect(places.lift(opening: 0, at: 0) == 0)
        let whole = CGFloat(count) * 64 + 276 - 64
        #expect(
            places.lift(opening: count - 1, at: 100 + places.length) == max(whole - places.room, 0),
            "The last row ends at the foot, with no room left under it",
        )
    }

    @Test("The list never runs ahead of the finger")
    func pace() {
        let places = places(30)
        for scrolled in stride(from: CGFloat(100), to: 100 + places.length, by: 10) {
            for row in places.rows.indices {
                let moved = places.lift(opening: row, at: scrolled + 10)
                    - places.lift(opening: row, at: scrolled)
                #expect(moved <= 10.001)
            }
        }
    }

    @Test("An open row taller than its room doesn't fit")
    func tooTall() {
        #expect(!places(3, room: 270).fits)
    }

    @Test("After Finish the rows start where the workout had them and the chart under the bar")
    func arrival() {
        func placing(_ part: FinishedPart, _ progress: CGFloat, chart: Bool) -> FinishedPlacing {
            FinishedPlacing(
                part,
                places: places(5),
                chart: 164,
                hasChart: chart,
                isPinned: true,
                opened: 0,
                moved: 0,
                arrival: .init(from: 220, progress: progress),
            )
        }
        #expect(placing(.list, 0, chart: false).place(at: 100) == 220)
        #expect(placing(.chart, 0, chart: false).place(at: 100) == -164)
        #expect(placing(.list, 1, chart: true).place(at: 100) == 164)
        #expect(placing(.chart, 1, chart: true).place(at: 100) == 0)
        #expect(placing(.chart, 1, chart: true).place(at: 700) == 0, "Held as the list scrolls")
        #expect(placing(.list, 1, chart: false).place(at: 100) == 0, "No heart rate")
    }
}
