import SwiftUI

/// The three parts of a `FinishedList`, from its top.
nonisolated enum FinishedPart {
    case title
    case chart
    case list
}

/// How far a finished workout's list has come from the workout: from 0, the rows where the workout
/// had them with nothing open and no chart, to 1.
nonisolated struct FinishedArrival: Equatable {
    /// Where the first row was, from the bar down; nil where it opens as it is, as from Log.
    var from: CGFloat?
    var progress: CGFloat = 1
}

/// Draws a part of a finished workout's list where it goes, whatever the scroll view has scrolled
/// it to (`FinishedPlaces`).
///
/// It animates: which row is open, `weights`, so the list moves as its rows change height, on one
/// curve; and `shown`, chasing `moved`, all the jumps the scroll position has made to a row opened
/// from a tap: the jump lands at once, drawn from where it was. The offset is worked out as the
/// scroll view scrolls (`visualEffect`), with no state of the screen's changing.
struct FinishedPlacing: ViewModifier, Animatable {
    let part: FinishedPart
    let places: FinishedPlaces
    /// The chart's height with the room around it.
    let chart: CGFloat
    /// Whether the chart stays under the bar and the list follows the scroll; else all of it
    /// scrolls as it lies.
    let isPinned: Bool
    let moved: CGFloat
    let from: CGFloat?
    var shown: CGFloat
    /// How open each row is.
    var weights: RailVector
    var arrived: CGFloat
    /// How far the chart is in.
    var charted: CGFloat

    init(
        _ part: FinishedPart,
        places: FinishedPlaces,
        chart: CGFloat,
        hasChart: Bool,
        isPinned: Bool,
        opened: Int?,
        moved: CGFloat,
        arrival: FinishedArrival,
    ) {
        self.part = part
        self.places = places
        self.chart = chart
        self.isPinned = isPinned
        self.moved = moved
        from = arrival.from
        shown = moved
        weights = RailVector(places.rows.indices.map { $0 == opened ? 1 : 0 })
        arrived = arrival.progress
        charted = hasChart ? 1 : 0
    }

    var animatableData: AnimatablePair<
        AnimatablePair<CGFloat, RailVector>,
        AnimatablePair<CGFloat, CGFloat>,
    > {
        get { AnimatablePair(AnimatablePair(shown, weights), AnimatablePair(arrived, charted)) }
        set {
            (shown, weights) = (newValue.first.first, newValue.first.second)
            (arrived, charted) = (newValue.second.first, newValue.second.second)
        }
    }

    func body(content: Content) -> some View {
        content.visualEffect { [self] part, proxy in
            let y = proxy.frame(in: .scrollView(axis: .vertical)).minY
            let offset = offset(laidOutAt: y)
            let under = under(at: y + offset)
            return part
                .offset(y: offset)
                .blur(radius: under * Spacing.sm)
                .opacity(opacity * (1 - under))
        }
    }

    /// How far it is drawn from where it is laid out, `y` from the bar down.
    nonisolated func offset(laidOutAt y: CGFloat) -> CGFloat {
        let above = switch part {
        case .title: CGFloat(0)
        case .chart: places.header
        case .list: places.header + chart
        }
        guard isPinned else {
            let end = y + moved - shown - (part == .list ? (1 - charted) * chart : 0)
            let start = switch part {
            case .title: from.map { $0 - places.header }
            case .chart: CGFloat?.none
            case .list: from
            }
            return arriving(from: start, to: end) - y
        }
        // Where the scroll is as drawn, on its way to where it has jumped.
        return place(at: above - y + shown - moved) - y
    }

    /// Where it goes, from the bar down, with the list scrolled to `scrolled`.
    nonisolated func place(at scrolled: CGFloat) -> CGFloat {
        let title = max(places.header - scrolled, 0)
        switch part {
        case .title:
            return arriving(from: from.map { $0 - places.header }, to: -scrolled)
        case .chart:
            // Down from under the bar; under a title that shows, it only fades.
            let hidden = title > 0 ? 0 : (1 - charted) * -chart
            return title + hidden
        case .list:
            let lift = weights.values.enumerated().reduce(CGFloat(0)) { lift, row in
                lift + row.element * places.lift(opening: row.offset, at: scrolled)
            }
            // Pulled past its end, it gives as any list does.
            let past = max(scrolled - places.header - places.length, 0)
            return arriving(from: from, to: title + charted * chart - lift - past)
        }
    }

    private nonisolated func arriving(from: CGFloat?, to end: CGFloat) -> CGFloat {
        from.map { $0 + (end - $0) * arrived } ?? end
    }

    /// How far the title, drawn at `y`, has gone under the bar, blurring and fading as it goes, as
    /// `fadesUnderBar(_:within:)` has it.
    private nonisolated func under(at y: CGFloat) -> CGFloat {
        guard part == .title, isPinned else { return 0 }
        return min(max(-y / max(places.header, 1), 0), 1)
    }

    private nonisolated var opacity: CGFloat {
        switch part {
        // The workout's own shows until the chart is down over it, and this one takes its place
        // out of sight above, or where all of it scrolls, in sight.
        case .title: from == nil || arrived >= 1 ? 1 : isPinned ? 0 : arrived
        case .chart: min(max(charted * 2, 0), 1)
        case .list: 1
        }
    }
}
