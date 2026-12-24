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
        let mark = try #require(trace.mark(nearest: 0.5, of: nil))
        link.isTouched = true
        link.pick(mark)
        #expect(link.lit == mark.exercise)
        link.isTouched = false
        #expect(link.mark == mark)
        #expect(link.lit == mark.exercise)
    }

    @Test("Scrolling by hand takes over from a set picked, but not while a finger is on the chart")
    func scrolling() throws {
        let link = link(endY: 500)
        try link.pick(#require(trace.mark(nearest: 1, of: nil)))
        scroll(link, to: 20, of: 500)
        #expect(link.lit == "Plank")
        link.isTouched = true
        link.scrolledByHand()
        #expect(link.lit == "Plank")
        link.isTouched = false
        link.scrolledByHand()
        #expect(link.lit == "Bench press")
    }
}
