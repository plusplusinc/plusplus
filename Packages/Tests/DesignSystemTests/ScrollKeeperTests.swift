import CoreGraphics
import Testing
@testable import DesignSystem

/// A page with three exercises 90 points high from 400 down.
@Suite("Where a finished workout's page scrolls as its exercises open and shut")
@MainActor
struct ScrollKeeperTests {
    /// Its list goes as far as `endY`, 0 for one that all shows.
    private func keeper(endY: CGFloat = 0) -> ScrollKeeper {
        let keeper = ScrollKeeper()
        for (index, name) in ["Bench press", "Pull-up", "Plank"].enumerated() {
            let top = 400 + CGFloat(index) * 90
            keeper.put(.init(id: name), at: top ... top + 90)
        }
        scroll(keeper, to: 0, of: endY)
        return keeper
    }

    private func scroll(_ keeper: ScrollKeeper, to y: CGFloat, of endY: CGFloat) {
        keeper.scrolled(to: .init(contentHeight: endY + 700, containerHeight: 700, scrolledY: y))
    }

    /// Bench press open 200 points taller, less the 20 of the lines it shows shut.
    private func opened(at y: CGFloat, of endY: CGFloat) -> ScrollKeeper {
        let keeper = keeper(endY: endY)
        scroll(keeper, to: y, of: endY)
        keeper.put(200, of: .opened, in: "Bench press")
        keeper.put(20, of: .shutLines, in: "Bench press")
        _ = keeper.open("Bench press", from: "Bench press")
        return keeper
    }

    @Test("The row tapped holds still while the one open above it shuts")
    func holds() {
        // Scrolled up by what shuts, and drawn as far up as that, so nothing has moved yet.
        let keeper = opened(at: 300, of: 900)
        let (y, lift) = keeper.open("Plank", from: "Plank")
        #expect(y == 120)
        #expect(lift == -180)

        // One below it that shuts moves nothing above.
        let below = opened(at: 300, of: 900)
        _ = below.open("Plank", from: "Plank")
        below.put(200, of: .opened, in: "Plank")
        #expect(below.open("Bench press", from: "Bench press") == (300, 0))
    }

    @Test("Near the top the page goes only as far as it can; near its end, only as far as it has")
    func holdsAtTheEnds() {
        #expect(opened(at: 100, of: 900).open("Plank", from: "Plank") == (0, -100))
        #expect(opened(at: 880, of: 900).open(nil, from: "Bench press") == (720, -160))
    }

    @Test("A second tap before the first has settled goes on from where the page is drawn")
    func holdsMidway() {
        let keeper = opened(at: 300, of: 900)
        keeper.lift = -60
        #expect(keeper.open("Plank", from: "Plank") == (180, -180))
    }

    @Test("What opens past the foot scrolls into view as it grows, and no farther")
    func growing() {
        let keeper = keeper(endY: 900)
        var asked: [CGFloat] = []
        keeper.scrollTo = { asked.append($0) }
        _ = keeper.open("Plank", from: "Plank")
        keeper.put(.init(id: "Plank"), at: 580 ... 690)
        #expect(asked.isEmpty)
        keeper.put(.init(id: "Plank"), at: 580 ... 760)
        #expect(asked == [60])
        keeper.growing = nil
        keeper.put(.init(id: "Plank"), at: 580 ... 800)
        #expect(asked == [60], "A finger takes over")
    }

    @Test("What opened is kept in view as the page's end moves, but not from VoiceOver's scroll")
    func grown() {
        let keeper = keeper(endY: 0)
        var asked: [CGFloat] = []
        keeper.scrollTo = { asked.append($0) }
        _ = keeper.open("Plank", from: "Plank")
        keeper.put(.init(id: "Plank"), at: 580 ... 760)
        asked = []
        // The page's end came in after the row.
        scroll(keeper, to: 0, of: 200)
        #expect(asked == [60])
        scroll(keeper, to: 60, of: 200)
        scroll(keeper, to: 0, of: 200)
        #expect(asked == [60], "Not pulled back")
    }

    @Test("With one above it shut at once, what opens is shown once the page is where it was sent")
    func swapped() {
        let keeper = opened(at: 300, of: 900)
        var asked: [CGFloat] = []
        keeper.scrollTo = { asked.append($0) }
        // With Reduce Motion the rows are where they end up before the page has scrolled.
        #expect(keeper.open("Plank", from: "Plank").y == 120)
        // Its top ends up 180 higher, at 400, and it is 460 tall.
        keeper.put(.init(id: "Plank"), at: 400 ... 860)
        #expect(asked.isEmpty)
        scroll(keeper, to: 120, of: 900)
        #expect(asked == [160])
    }

    /// With a chart 140 high held at the bar, over the three.
    private func charted(endY: CGFloat = 900) -> ScrollKeeper {
        let keeper = keeper(endY: endY)
        keeper.exercises = ["Bench press", "Pull-up", "Plank"]
        keeper.chart = 260 ... 400
        keeper.isPinned = true
        return keeper
    }

    @Test("A row tapped partly under the chart glides clear of it, and one clear of it stays")
    func clearOfTheChart() {
        let keeper = charted()
        // The chart's foot is at 450, over the first 50 of the row's 90.
        scroll(keeper, to: 310, of: 900)
        let (y, lift) = keeper.open("Bench press", from: "Bench press")
        #expect(y == 400 - 140 - Spacing.xs)
        #expect(lift == y - 310)
        let clear = charted()
        scroll(clear, to: 200, of: 900)
        #expect(clear.open("Pull-up", from: "Pull-up") == (200, 0))
    }

    @Test("One opened from the chart comes to just under it, unless it is in view")
    func fromTheChart() {
        let keeper = charted()
        scroll(keeper, to: 500, of: 900)
        let (y, lift) = keeper.open("Bench press", from: "Bench press", toTop: true)
        #expect(y == 400 - 140 - Spacing.xs)
        #expect(lift == y - 500)
        let inView = charted()
        #expect(inView.open("Plank", from: "Plank", toTop: true) == (0, 0))
    }

    @Test("The rows on the screen follow the scroll, a part of a row at a time")
    func rowsOnScreen() {
        let keeper = charted()
        #expect(keeper.light.rows == .all, "At the top the whole line is lit")
        scroll(keeper, to: 80, of: 900)
        #expect(keeper.light.rows == RowsOnScreen(top: 0, bottom: 3, blend: 0.5))
        scroll(keeper, to: 305, of: 900)
        #expect(keeper.light.rows == RowsOnScreen(top: 0.5, bottom: 3, blend: 1))
        scroll(keeper, to: -40, of: 900)
        #expect(keeper.light.rows == .all, "Pulled down past the top")
    }

    @Test("Pulled past its end, the page lights what it does at its end")
    func rowsPastTheEnd() {
        let keeper = charted(endY: 305)
        scroll(keeper, to: 305, of: 305)
        let atEnd = keeper.light.rows
        #expect(atEnd == RowsOnScreen(top: 0.5, bottom: 3, blend: 1))
        scroll(keeper, to: 700, of: 305)
        #expect(keeper.light.rows == atEnd)
    }

    @Test("A page that all shows keeps the whole line lit")
    func allShows() {
        let keeper = charted(endY: 0)
        scroll(keeper, to: 60, of: 0)
        #expect(keeper.light.rows == .all)
    }

    @Test("The whole line is lit with no row on the screen yet, and where the chart scrolls away")
    func noRowsShow() {
        let keeper = charted()
        // The rows start 20 above the foot of the page's area, 700 high.
        keeper.chart = 700 ... 840
        for (index, name) in keeper.exercises.enumerated() {
            let top = 840 + CGFloat(index) * 90
            keeper.put(.init(id: name), at: top ... top + 90)
        }
        scroll(keeper, to: 140, of: 900)
        #expect(keeper.light.rows.blend == 0)
        scroll(keeper, to: 160, of: 900)
        #expect(keeper.light.rows.blend == 0.125)
        keeper.isPinned = false
        #expect(keeper.light.rows == .all)
    }

    @Test("What is shown is scrolled to only as far as it takes, clear of the top")
    func show() {
        func y(_ place: ClosedRange<CGFloat>, from: CGFloat) -> CGFloat? {
            ScrollKeeper.Scroll(y: from, endY: 900, height: 600).y(toShow: place, margin: 100)
        }
        #expect(y(500 ... 600, from: 300) == nil)
        #expect(y(850 ... 950, from: 300) == 350, "Below: its foot comes to the bottom")
        #expect(y(350 ... 450, from: 300) == 250, "Too near the top: its top comes clear of it")
        #expect(y(500 ... 1200, from: 0) == 400, "Too tall: from its top")
        #expect(y(1450 ... 1550, from: 300) == 900, "No farther than the list goes")
        #expect(y(20 ... 80, from: 300) == 0)
    }
}
