import SwiftUI

/// Where a finished workout's page is scrolled and where its rows are, for a tap that opens one to
/// leave the page where it was and for what opens to come into view, clear of the chart
/// (`ExerciseScroll`). Every place is in the content's own points, down from its top.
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
        }
    }

    var scrollTo: (CGFloat) -> Void = { _ in }
    /// Where the chart is while it isn't held at the bar; empty with none.
    var chart: ClosedRange<CGFloat> = 0 ... 0
    /// Whether the chart stops at the bar as the page scrolls on.
    var isPinned = false
    /// Where the exercise growing ends up, once what is above it has shut.
    private var growingTop: CGFloat?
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
    /// under the chart or past the foot, it glides clear.
    func open(
        _ id: String?,
        from row: String,
    ) -> (y: CGFloat, lift: CGFloat) {
        let last = open
        let shuts = last.map { max((opened[$0] ?? 0) - (shutLines[$0] ?? 0), 0) } ?? 0
        let isAbove = last.flatMap { places[Place(id: $0)] }.map {
            $0.lowerBound < places[Place(id: row)]?.lowerBound ?? 0
        } ?? false
        open = id
        growing = id
        var y = scroll.y - lift - (isAbove ? shuts : 0)
        if id == nil {
            // Nothing opens to take its room, so the page may end short of here.
            y = min(y, scroll.endY - shuts)
        } else if let place = places[Place(id: row)] {
            let top = place.lowerBound - (isAbove ? shuts : 0)
            growingTop = top
            var from = scroll
            from.y = max(y, 0)
            let foot = top + place.upperBound - place.lowerBound
            y = from.y(toShow: top ... foot, margin: margin) ?? y
        }
        y = max(y, 0)
        asked = y
        return (y, lift + y - scroll.y)
    }

    func put(_ place: Place, at frame: ClosedRange<CGFloat>) {
        places[place] = frame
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
        guard let growing, let y = y(toShow: growing, lift: lift),
              abs(y - scroll.y) >= 0.5 else { return }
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
