import Foundation
import Testing
@testable import DesignSystem

/// A drag across a page of stacks, worked through the drag's own steps, with no touch and no
/// layout: which stack a held row is over, where its gap opens, what each stack shows, and what a
/// drop stores. Where a gap goes among one stack's rows is `RailDragTests`'.
@MainActor
@Suite("Reorder drag")
struct ReorderDragTests {
    private enum Stack {
        case home
        case next
        /// Has row 2 too.
        case shared
        case empty
    }

    /// Four cards down a page, each with 40 pt over its rows and 50 pt under them, 10 pt apart,
    /// every row 50 pt tall. A row is lifted by its middle, so the finger is at the card's.
    @MainActor
    private final class Page {
        static let rows: [Stack: [Int]] = [
            .home: [1, 2, 3], .next: [4, 5], .shared: [2, 6], .empty: [],
        ]
        static let height: CGFloat = 50

        let drag = ReorderDrag<Stack, Int>()
        let edges = RailEdges()
        /// Which stack places a row itself, last until it is let go, and the rows it then shows.
        var dealt: (stack: Stack, rows: [Int])?
        private(set) var moves: [[Int]] = []
        private(set) var crossings: [ReorderCrossing<Stack, Int>] = []

        /// The tops of the stacks' rows: 100, 350, 550, and 750.
        init() {
            var top: CGFloat = 60
            for stack in [Stack.home, .next, .shared, .empty] {
                let ids = Self.rows[stack] ?? []
                let rows = CGFloat(ids.count) * Self.height
                let place = drag.place(of: stack)
                place.ids = ids
                place.heights = Dictionary(uniqueKeysWithValues: ids.map { ($0, Self.height) })
                place.frame = CGRect(x: 0, y: top + 40, width: 300, height: rows)
                place.zone = top ... top + 40 + rows + 50
                top += 40 + rows + 50 + 10
            }
            edges.scroll = ScrollExtent(contentHeight: 3000, containerHeight: 600, scrolledY: 0)
            edges.scrollTo = { _ in }
            drag.entry = { [weak self] row, stack in
                if Self.rows[stack]?.contains(row) == true {
                    return .refused
                }
                return self?.dealt?.stack == stack ? .last : .placed
            }
            drag.onCross = { [weak self] crossing in
                self?.crossings.append(crossing)
                return self?.dealt?.rows ?? crossing.rows
            }
        }

        private func finger(_ middle: CGFloat, onScreen y: CGFloat = 300) -> RailDrag.Finger {
            RailDrag.Finger(inRail: middle, inScrollView: y)
        }

        /// Lifts `row` of the first stack.
        func lift(_ row: Int = 2) -> Self {
            let middle = 100 + (CGFloat(row) - 0.5) * Self.height
            drag.lift(row, in: .home, at: finger(middle), edges: edges, reduceMotion: false)
            return self
        }

        /// The card's middle to `middle` on the page, the finger at `y` on the screen.
        @discardableResult
        func move(to middle: CGFloat, onScreen y: CGFloat = 300) -> Self {
            guard let row = drag.held?.lifted else { return self }
            drag.move(row, of: .home, to: finger(middle, onScreen: y))
            return self
        }

        func letGo(onScreen y: CGFloat = 300, cancelled: Bool = false) {
            guard let row = drag.held?.lifted else { return }
            drag.letGo(row, of: .home, at: finger(0, onScreen: y), cancelled: cancelled) {
                moves.append($0)
            }
        }

        /// What `stack` shows top to bottom: its rows, nil for the gap, and nothing for a row that
        /// takes no room.
        func shows(_ stack: Stack) -> [Int?] {
            let ids = Self.rows[stack] ?? []
            guard let held = drag.held else { return ids }
            return held.items(ids, in: stack)
                .filter { !held.isAway($0, from: stack) }
                .map { item in
                    guard case let .row(row) = item, !held.isLifted(item, in: stack)
                    else { return nil }
                    return row
                }
        }
    }

    @Test("A card is over the stack its middle is in, or, in none, the last it was in")
    func overAStack() {
        let page = Page().lift()
        // Down out of the first, 60 to 300, across the room under it, and into the second.
        for (middle, over) in [
            (-200, Stack.home), (303, .home), (307, .home), (312, .next),
            // The first is shorter by the row now, 60 to 250, and the second starts at 260.
            (257, .next), (253, .next), (248, .home),
            // Past them all, from one and then from another.
            (312, .next), (2000, .next), (750, .empty), (2000, .empty),
        ] as [(CGFloat, Stack)] {
            page.move(to: middle)
            #expect(page.drag.held?.over == over, "with its middle at \(middle)")
        }
    }

    @Test("Leaving a stack for one that touches it takes the dead band")
    func deadBand() {
        let page = Page()
        page.drag.place(of: .next).zone = 300 ... 500
        for (middle, over) in [(303, Stack.home), (305, .next)] as [(CGFloat, Stack)] {
            page.lift().move(to: middle)
            #expect(page.drag.held?.over == over, "with its middle at \(middle)")
            page.drag.forget(.home)
        }
    }

    @Test("Over another stack, a gap opens there at the place nearest the card, and its own closes")
    func gapInAnother() {
        let page = Page().lift()
        for (middle, shown) in [
            (325, [nil, 4, 5]), (375, [4, nil, 5]), (425, [4, 5, nil]),
        ] as [(CGFloat, [Int?])] {
            page.move(to: middle)
            #expect(page.shows(.next) == shown)
            #expect(page.shows(.home) == [1, 3])
            #expect(page.drag.placeCount(of: [1, 2, 3], in: .home) == 2)
            #expect(page.drag.placeCount(of: [4, 5], in: .next) == 3)
        }
        page.move(to: 125)
        #expect(page.shows(.home) == [nil, 1, 3])
        #expect(page.shows(.next) == [4, 5])
    }

    @Test("Its own closes where its gap was as it left, with no second gap on the way")
    func closesWhereItLeft() {
        let page = Page().lift(1).move(to: 225).move(to: 325)
        #expect(page.drag.held?.items([1, 2, 3], in: .home) == [.row(2), .row(3), .row(1)])
    }

    @Test("An empty stack has one place, and one left empty has none")
    func empty() {
        let page = Page().lift().move(to: 800)
        #expect(page.shows(.empty) == [nil])
        #expect(page.drag.placeCount(of: [], in: .empty) == 1)
        #expect(page.drag.placeCount(of: [2], in: .home) == 0)
    }

    @Test("The same row in a third stack stays there, held or dropped")
    func inAThird() throws {
        let page = Page().lift().move(to: 375)
        #expect(page.shows(.shared) == [2, 6])
        // Settling, it is in the second's rows, hidden there alone, under its card.
        let dropped = try #require(page.drag.held).dropped
        #expect(dropped.items([2, 6], in: .shared) == [.row(2), .row(6)])
        #expect(!dropped.isLifted(.row(2), in: .shared))
        #expect(dropped.items([4, 2, 5], in: .next) == [.row(4), .row(2), .row(5)])
        #expect(dropped.isLifted(.row(2), in: .next))
        #expect(!dropped.isAway(.row(2), from: .next))
    }

    @Test("Over one that has it already no gap opens, its own place does, and it goes back")
    func refused() {
        let page = Page().lift().move(to: 325)
        let ticks = page.drag.ticks
        page.move(to: 600)
        #expect(page.drag.held?.over == .shared)
        #expect(page.shows(.shared) == [2, 6])
        #expect(page.shows(.next) == [4, 5])
        #expect(page.shows(.home) == [1, nil, 3])
        #expect(page.drag.ticks == ticks)
        page.letGo()
        #expect(page.drag.cardTop == 150)
        #expect(page.crossings.isEmpty && page.moves.isEmpty)
    }

    @Test("Over one that places it itself, one gap opens after its last row, wherever the card is")
    func last() {
        let page = Page().lift()
        page.dealt = (.next, [2, 4, 5])
        for middle in [325, 375, 425] as [CGFloat] {
            page.move(to: middle)
            #expect(page.shows(.next) == [4, 5, nil])
        }
        #expect(page.drag.ticks == 1)
        // Let go, it lowers onto the place it was given.
        page.letGo()
        #expect(page.drag.cardTop == 300)
    }

    @Test("Let go over another stack, it is told once, with its rows as dropped, and settles there")
    func dropInAnother() throws {
        let page = Page().lift().move(to: 375)
        page.letGo()
        page.letGo()
        let crossing = try #require(page.crossings.first)
        #expect(page.crossings.count == 1)
        #expect(crossing.row == 2 && crossing.from == .home && crossing.to == .next)
        #expect(crossing.rows == [4, 2, 5])
        #expect(page.moves.isEmpty)
        // The second's rows start at 300, the first shorter by the row.
        #expect(page.drag.cardTop == 350)
    }

    @Test("Let go over its own stack, its new order is told, and one dropped where it was isn't")
    func dropAtHome() {
        let page = Page().lift().move(to: 325).move(to: 125)
        page.letGo()
        #expect(page.moves == [[2, 1, 3]])
        #expect(page.crossings.isEmpty)
        let still = Page().lift().move(to: 325).move(to: 175)
        still.letGo()
        #expect(still.moves.isEmpty && still.crossings.isEmpty)
    }

    @Test("Over a bar its own place opens again, and let go there, or cancelled, it goes back")
    func goesBack() {
        let page = Page().lift().move(to: 325).move(to: 325, onScreen: -10)
        #expect(page.shows(.home) == [1, nil, 3])
        #expect(page.shows(.next) == [4, 5])
        #expect(page.drag.ticks == 1)
        page.letGo(onScreen: -10)
        let cancelled = Page().lift().move(to: 325)
        cancelled.letGo(cancelled: true)
        for page in [page, cancelled] {
            #expect(page.drag.cardTop == 150)
            #expect(page.crossings.isEmpty && page.moves.isEmpty)
        }
    }

    @Test("One tick each time the gap opens at a new place, in either stack")
    func ticks() {
        let page = Page().lift()
        for (middle, ticks) in [
            (180, 0), (225, 1), (325, 2), (330, 2), (375, 3), (225, 4),
        ] as [(CGFloat, Int)] {
            page.move(to: middle)
            #expect(page.drag.ticks == ticks, "with its middle at \(middle)")
        }
        #expect(page.drag.lifts == 1)
    }

    @Test("The page scrolling under a still finger brings the next stack under the card")
    func scrolls() {
        let page = Page().lift().move(to: 270, onScreen: 595)
        #expect(page.drag.held?.over == .home)
        for _ in 0 ..< 6 {
            page.edges.step(by: 1.0 / 60)
        }
        #expect(page.drag.held?.over == .next)
        #expect(page.shows(.next).contains(nil))
    }

    @Test("A held row that goes from its stack is let go, and another lifts")
    func rowGone() {
        let page = Page().lift().move(to: 325)
        page.drag.forget(rowsNotIn: [4, 5], of: .next)
        #expect(page.drag.held != nil)
        page.drag.forget(rowsNotIn: [1, 3], of: .home)
        #expect(page.drag.held == nil)
        #expect(!page.edges.isHeld)
        #expect(page.lift(3).drag.held?.lifted == 3)
        // Its whole stack going does the same.
        page.drag.forget(.next)
        #expect(page.drag.held != nil)
        page.drag.forget(.home)
        #expect(page.drag.held == nil)
    }
}

/// A page that changes under a hold: Routine's day lines come once the log is read, and a workout
/// alone in its card leaves that with no rows.
extension ReorderDragTests {
    @Test("The card stays as wide as its row, where it was, as its stack is left with no width")
    func keepsItsWidth() throws {
        let page = Page().lift().move(to: 375)
        let row = page.drag.place(of: .home).frame
        let dropped = try #require(page.drag.held).dropped
        page.drag.place(of: .home).frame = CGRect(x: 150, y: row.minY, width: 0, height: 0)
        let card = page.drag.cardFrame(of: dropped)
        #expect(card.minX == row.minX && card.width == row.width)
    }

    @Test("Rows growing under a hold move the stacks under them, for its gap and its drop")
    func rowsGrow() {
        // The second's rows start at 300, the first shorter by the row held, and at 320 with 20
        // more in row 1.
        let page = Page().lift().move(to: 375)
        page.drag.measured(70, of: 1, in: .home)
        page.move(to: 360)
        #expect(page.shows(.next) == [nil, 4, 5])
        // The first is 60 to 270 now, and was to 250.
        page.move(to: 265)
        #expect(page.drag.held?.over == .home)
        page.move(to: 360)
        page.letGo()
        #expect(page.drag.cardTop == 320)

        // Gone again, everything is back.
        let shrunk = Page().lift().move(to: 375)
        shrunk.drag.measured(70, of: 1, in: .home)
        shrunk.drag.measured(50, of: 1, in: .home)
        shrunk.letGo()
        #expect(shrunk.drag.cardTop == 350)
    }

    @Test("The held row growing makes its gap as much taller, wherever that is")
    func heldRowGrows() {
        let page = Page().lift().move(to: 375)
        page.drag.measured(70, of: 2, in: .home)
        #expect(page.drag.held?.height == 70)
        page.letGo()
        #expect(page.drag.cardTop == 350)
        // At home, the card's middle is at 322, and the first is 60 to 320 now.
        let still = Page().lift()
        still.drag.measured(70, of: 2, in: .home)
        still.move(to: 312)
        #expect(still.drag.held?.over == .home)
    }
}
