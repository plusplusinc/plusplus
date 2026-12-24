import CoreGraphics
import Testing
@testable import DesignSystem

/// A page with a chart, and three exercises 90 points high from 400 down.
@Suite("Which exercise a finished workout's page has lit")
@MainActor
struct HeartRateLinkTests {
    private let trace = HeartRateTrace.sample(["Bench press", "Pull-up", "Plank"])

    /// Its list goes as far as `endY`, 0 for one that all shows.
    private func link(endY: CGFloat = 0) -> HeartRateLink {
        let link = HeartRateLink()
        link.hasChart = true
        for (index, name) in ["Bench press", "Pull-up", "Plank"].enumerated() {
            let top = 400 + CGFloat(index) * 90
            link.put(.init(id: name), isExercise: true, at: top ... top + 90)
        }
        scroll(link, to: 0, of: endY)
        return link
    }

    private func scroll(_ link: HeartRateLink, to y: CGFloat, of endY: CGFloat) {
        link.scrolled(
            to: .init(contentHeight: endY + 700, containerHeight: 700, scrolledY: y),
            leastHeight: 480,
        )
    }

    @Test("A tap lights the nearest set's exercise, and it stays lit once the finger lifts")
    func tap() throws {
        let link = link()
        #expect(link.lit == nil)
        let mark = try #require(trace.marks.mark(nearest: 0.5))
        link.isTouched = true
        link.pick(mark)
        #expect(link.lit == mark.exercise)
        link.isTouched = false
        #expect(link.mark == mark)
        #expect(link.lit == mark.exercise)
    }

    @Test("Scrolling by hand takes over from a set picked, but not while a finger is on the chart")
    func scrolling() {
        let link = link(endY: 500)
        link.pick(trace.marks.mark(nearest: 1))
        scroll(link, to: 20, of: 500)
        #expect(link.lit == "Plank")
        link.isTouched = true
        link.scrolledByHand()
        #expect(link.lit == "Plank")
        link.isTouched = false
        link.scrolledByHand()
        #expect(link.lit == "Bench press")
    }

    @Test("The one open stays lit while any of it shows, but for a finger on the chart")
    func open() {
        let link = link(endY: 900)
        _ = link.open("Pull-up", from: "Pull-up")
        #expect(link.lit == "Pull-up")
        link.fix(4)
        #expect(link.picked(in: trace)?.id == 4)

        link.pick(trace.marks.mark(nearest: 0))
        #expect(link.lit == "Bench press")
        #expect(link.picked(in: trace)?.id == 0)
        link.scrolledByHand()
        #expect(link.lit == "Pull-up")
        #expect(link.picked(in: trace)?.id == 4, "The set being put right again")

        // Its foot, at 580, goes under the bar, and the end lights the last.
        scroll(link, to: 570, of: 900)
        #expect(link.lit == "Pull-up")
        scroll(link, to: 900, of: 900)
        #expect(link.lit == "Plank")
        #expect(link.picked(in: trace) == nil)
        scroll(link, to: 0, of: 900)
        _ = link.open(nil, from: "Pull-up")
        #expect(link.lit == nil)
    }

    @Test("Shutting the one open lights no other, until the page is scrolled by hand")
    func shut() {
        let link = link(endY: 30)
        _ = link.open("Bench press", from: "Bench press")
        _ = link.open(nil, from: "Bench press")
        scroll(link, to: 30, of: 30)
        #expect(link.lit == nil)
        link.scrolledByHand()
        #expect(link.lit == "Plank")
    }

    /// Bench press open 200 points taller, less the 20 of the lines it shows shut.
    private func opened(at y: CGFloat, of endY: CGFloat) -> HeartRateLink {
        let link = link(endY: endY)
        scroll(link, to: y, of: endY)
        link.put(200, of: .opened, in: "Bench press")
        link.put(20, of: .shutLines, in: "Bench press")
        _ = link.open("Bench press", from: "Bench press")
        return link
    }

    @Test("The row tapped holds still while the one open above it shuts")
    func holds() {
        // Scrolled up by what shuts, and drawn as far up as that, so nothing has moved yet.
        let link = opened(at: 300, of: 900)
        let (y, lift) = link.open("Plank", from: "Plank")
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
        let link = opened(at: 300, of: 900)
        link.lift = -60
        #expect(link.open("Plank", from: "Plank") == (180, -180))
    }

    @Test("What opens past the foot scrolls into view as it grows, and no farther")
    func growing() {
        let link = link(endY: 900)
        var asked: [CGFloat] = []
        link.scrollTo = { asked.append($0) }
        _ = link.open("Plank", from: "Plank")
        link.put(.init(id: "Plank"), isExercise: true, at: 580 ... 690)
        #expect(asked.isEmpty)
        link.put(.init(id: "Plank"), isExercise: true, at: 580 ... 760)
        #expect(asked == [60])
        link.scrolledByHand()
        link.put(.init(id: "Plank"), isExercise: true, at: 580 ... 800)
        #expect(asked == [60], "A finger takes over")
    }

    @Test("What opened is kept in view as the page's end moves, but not from VoiceOver's scroll")
    func grown() {
        let link = link(endY: 0)
        var asked: [CGFloat] = []
        link.scrollTo = { asked.append($0) }
        _ = link.open("Plank", from: "Plank")
        link.put(.init(id: "Plank"), isExercise: true, at: 580 ... 760)
        asked = []
        // The page's end came in after the row.
        scroll(link, to: 0, of: 200)
        #expect(asked == [60])
        scroll(link, to: 60, of: 200)
        scroll(link, to: 0, of: 200)
        #expect(asked == [60], "Not pulled back")
    }

    @Test("With one above it shut at once, what opens is shown once the page is where it was sent")
    func swapped() {
        let link = opened(at: 300, of: 900)
        var asked: [CGFloat] = []
        link.scrollTo = { asked.append($0) }
        // With Reduce Motion the rows are where they end up before the page has scrolled.
        #expect(link.open("Plank", from: "Plank").y == 120)
        link.put(.init(id: "Plank"), isExercise: true, at: 580 ... 860)
        #expect(asked.isEmpty)
        scroll(link, to: 120, of: 900)
        #expect(asked == [160])
    }
}
