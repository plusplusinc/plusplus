import SwiftUI

/// Where a finished workout's page is scrolled and where its rows are, for a tap that opens one to
/// leave the page where it was, for what opens to come into view, clear of the chart, and for the
/// chart to light what is on the screen (`ExerciseScroll`). Every place is in the content's own
/// points, down from its top.
final class ScrollKeeper {
    /// What is where: a row, or one of the parts that show as one.
    struct Place: Hashable {
        let id: AnyHashable
        var part = 0
    }

    /// Where the page is scrolled, and how far it goes.
    struct Scroll: Equatable {
        var y: CGFloat
        var endY: CGFloat
        /// The area between the bars.
        var height: CGFloat

        /// Where to scroll to show all of `place`, `margin` clear of the top, and no farther; nil
        /// where it shows already. One too tall shows from its top.
        func y(toShow place: ClosedRange<CGFloat>, margin: CGFloat) -> CGFloat? {
            let highest = place.lowerBound - margin
            let lowest = place.upperBound - height
            let next = min(max(min(max(y, lowest), highest), 0), endY)
            return abs(next - y) < 0.5 ? nil : next
        }
    }

    nonisolated static let space = "page"
    /// The shortest area between the bars that the chart is held in.
    static let leastHeight: CGFloat = 480

    /// How far down the page is drawn from where it is scrolled to (`PageLift`).
    var lift: CGFloat = 0
    /// What is kept in view as it grows, until something else moves the page, and the scroll that
    /// does it.
    var growing: AnyHashable? {
        didSet {
            growingTop = nil
            goal = nil
        }
    }

    var scrollTo: (CGFloat) -> Void = { _ in }
    /// Where the chart is while it isn't held at the bar; empty with none.
    var chart: ClosedRange<CGFloat> = 0 ... 0 {
        didSet { follow() }
    }

    /// Whether the chart stops at the bar as the page scrolls on.
    var isPinned = false {
        didSet { follow() }
    }

    /// The exercises the chart tells of, in the list's order.
    var exercises: [String] = [] {
        didSet { follow() }
    }

    let light = HeartRateLight()
    /// Where the exercise growing ends up, once what is above it has shut.
    private var growingTop: CGFloat?
    /// Where to scroll to as soon as the page is long enough, for one opened from the chart.
    private var goal: CGFloat?
    private(set) var scroll = Scroll(y: 0, endY: 0, height: 0)
    /// Where the page was last asked to scroll for that.
    private var asked: CGFloat = 0
    /// The exercise open.
    private var open: String?
    /// How tall what each exercise opens is, and the line its row shows only while shut.
    private var opened: [String: CGFloat] = [:]
    private var shutLines: [String: CGFloat] = [:]
    private var places: [Place: ClosedRange<CGFloat>] = [:]

    func scrolled(to extent: ScrollExtent) {
        let last = scroll
        scroll = .init(y: extent.scrolledY, endY: extent.endY, height: extent.containerHeight)
        follow()
        // Not for a scroll nothing here asked for, as VoiceOver's: that would pull it back.
        if scroll.endY != last.endY || scroll.height != last.height
            || abs(scroll.y - asked) <= ScrollExtent.slack
        {
            keepUp()
        }
    }

    /// Opens the exercise `id`, or none, shutting the one open, and gives where to scroll to at
    /// once and how far down from there to draw the page (`PageLift`), for the row tapped, `row`,
    /// to hold still on the screen while what is above it shuts, as the lift runs to 0. Scrolled
    /// too near the top for that, the row comes up the rest of the way with what shut; partly
    /// under the chart or past the foot, it glides clear. With `toTop`, from the chart, a row not
    /// in view glides to just under it.
    func open(
        _ id: String?,
        from row: String,
        toTop: Bool = false,
    ) -> (y: CGFloat, lift: CGFloat) {
        let last = open
        let shuts = last.map { max((opened[$0] ?? 0) - (shutLines[$0] ?? 0), 0) } ?? 0
        let isAbove = last.flatMap { places[Place(id: $0)] }.map {
            $0.lowerBound < places[Place(id: row)]?.lowerBound ?? 0
        } ?? false
        let goesToTop = toTop && !isInView(row)
        open = id
        growing = id
        var y = scroll.y - lift - (isAbove ? shuts : 0)
        if id == nil {
            // Nothing opens to take its room, so the page may end short of here.
            y = min(y, scroll.endY - shuts)
        } else if let place = places[Place(id: row)] {
            let top = place.lowerBound - (isAbove ? shuts : 0)
            growingTop = top
            if goesToTop {
                goal = max(top - margin, 0)
                y = min(top - margin, scroll.endY)
            } else {
                var from = scroll
                from.y = max(y, 0)
                let foot = top + place.upperBound - place.lowerBound
                y = from.y(toShow: top ... foot, margin: margin) ?? y
            }
        }
        y = max(y, 0)
        asked = y
        return (y, lift + y - scroll.y)
    }

    func put(_ place: Place, at frame: ClosedRange<CGFloat>) {
        places[place] = frame
        follow()
        if place.id == growing {
            keepUp()
        }
    }

    func put(_ height: CGFloat, of part: ExercisePart, in exercise: String) {
        switch part {
        case .opened: opened[exercise] = height
        case .shutLines: shutLines[exercise] = height
        }
    }

    func remove(_ place: Place) {
        places[place] = nil
    }

    private func keepUp() {
        guard let growing, let y = goal.map({ min($0, scroll.endY) })
            ?? y(toShow: growing, lift: lift), abs(y - scroll.y) >= 0.5 else { return }
        asked = y
        scrollTo(y)
    }

    /// How far from the top of the page's area what is shown stays: clear of the chart, whose own
    /// foot has room.
    private var margin: CGFloat {
        isPinned && chart.upperBound > chart.lowerBound
            ? chart.upperBound - chart.lowerBound + Spacing.xs
            : Spacing.md
    }

    /// The part of the page that shows under the chart, scrolled to `y`.
    private func visible(at y: CGFloat) -> ClosedRange<CGFloat> {
        let covered = isPinned ? chart.upperBound - chart.lowerBound : 0
        let top = max(chart.upperBound, y + covered)
        return top ... max(top, y + scroll.height)
    }

    /// Whether all of the exercise `id`'s row is in view, or, open, its top.
    private func isInView(_ id: String) -> Bool {
        guard let place = places[Place(id: id)] else { return false }
        let foot = id == open ? place.lowerBound + Touch.minimum : place.upperBound
        let visible = visible(at: scroll.y - lift)
        return visible.lowerBound <= place.lowerBound + ScrollExtent.slack
            && foot <= visible.upperBound + ScrollExtent.slack
    }

    /// Where to scroll to have the exercise `id`, already open, just under the chart; nil where
    /// it is in view.
    func y(toTop id: String) -> CGFloat? {
        guard !isInView(id), let place = places[Place(id: id)] else { return nil }
        return min(max(place.lowerBound - margin, 0), scroll.endY)
    }

    /// How far down the page the whole line has given way to the part on the screen.
    private static let blend: CGFloat = 160

    private func follow() {
        light.show(rowsOnScreen)
    }

    private var rowsOnScreen: RowsOnScreen {
        // Whole where all of it shows, pulled past an end too, and where the chart scrolls away.
        guard isPinned, scroll.endY > ScrollExtent.slack else { return .all }
        let y = min(scroll.y - lift, scroll.endY)
        guard y > 0 else { return .all }
        let visible = visible(at: y)
        // Whole until rows show too, where large text has them start past the foot.
        let shown = visible.upperBound - visible.lowerBound
        return RowsOnScreen(
            top: row(at: visible.lowerBound),
            bottom: row(at: visible.upperBound),
            blend: min(y / Self.blend, shown / Self.blend, 1),
        )
    }

    /// How many rows down the list `y` is, with how much of the one it is in.
    private func row(at y: CGFloat) -> Double {
        for (index, id) in exercises.enumerated() {
            guard let place = places[Place(id: id)] else { continue }
            if y < place.upperBound {
                let height = place.upperBound - place.lowerBound
                return Double(index) + max(y - place.lowerBound, 0) / max(height, 1)
            }
        }
        return Double(exercises.count)
    }

    /// Where to scroll to show the row or the part of one known as `id`, the page drawn `lift`
    /// down from there; nil where it shows.
    func y(toShow id: AnyHashable, lift: CGFloat) -> CGFloat? {
        let parts = places.filter { $0.key.id == id && $0.value.lowerBound < $0.value.upperBound }
            .values
        guard let top = parts.map(\.lowerBound).min(), let foot = parts.map(\.upperBound).max()
        else { return nil }
        if id == growing, let growingTop {
            // By where it ends up, not where it is drawn on the way there.
            return scroll.y(toShow: growingTop ... growingTop + foot - top, margin: margin)
        }
        return scroll.y(toShow: top + lift ... foot + lift, margin: margin)
    }
}

/// The parts of an exercise's row that are there only while it is open, or only while it is shut.
enum ExercisePart {
    case opened
    case shutLines
}

/// The page drawn `lift` below where it is scrolled to. Animatable, so it is worked out frame by
/// frame with the folds it makes up for: as an offset, it would run ahead of them.
struct PageLift: ViewModifier, Animatable {
    var lift: CGFloat
    let keeper: ScrollKeeper

    nonisolated var animatableData: CGFloat {
        get { lift }
        set { lift = newValue }
    }

    func body(content: Content) -> some View {
        keeper.lift = lift
        return content.offset(y: lift)
    }
}
