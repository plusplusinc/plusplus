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

/// Draws a part of a finished workout's list where the scroll view has it, but for its motions.
///
/// It animates `shown`, chasing `moved`, all the jumps the scroll position has made to a row being
/// opened: the jump lands at once, drawn from where it was, on the curve the rows change height on;
/// and what comes in after Finish. Held a `lift` short of it, it is drawn where it was. The offset
/// is worked out as the scroll view scrolls
/// (`visualEffect`), with no state of the screen's changing.
struct FinishedPlacing: ViewModifier, Animatable {
    let part: FinishedPart
    /// How tall the title is, over the chart, and the chart, with the room around each.
    let header: CGFloat
    let chart: CGFloat
    /// The room over the list where there is no chart.
    let gap: CGFloat
    let moved: CGFloat
    let from: CGFloat?
    var shown: CGFloat
    var arrived: CGFloat
    /// How far the chart is in.
    var charted: CGFloat

    init(
        _ part: FinishedPart,
        header: CGFloat,
        chart: CGFloat,
        gap: CGFloat = 0,
        hasChart: Bool,
        moved: CGFloat,
        lift: CGFloat = 0,
        arrival: FinishedArrival,
    ) {
        self.part = part
        self.header = header
        self.chart = chart
        self.gap = gap
        self.moved = moved
        from = arrival.from
        shown = moved - lift
        arrived = arrival.progress
        charted = hasChart ? 1 : 0
    }

    var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(shown, AnimatablePair(arrived, charted)) }
        set {
            shown = newValue.first
            (arrived, charted) = (newValue.second.first, newValue.second.second)
        }
    }

    func body(content: Content) -> some View {
        // Each value it is drawn from is already on its way, so the effect is not animated again:
        // that starts from where it was before the scroll jumped.
        content.animation(nil) { content in
            content.visualEffect { [self] part, proxy in
                let y = proxy.frame(in: .scrollView(axis: .vertical)).minY
                let place = place(laidOutAt: y)
                let under = under(at: place)
                return part
                    .offset(y: place - y)
                    .blur(radius: under * Spacing.sm)
                    .opacity(opacity(laidOutAt: y) * (1 - under))
            }
        }
    }

    /// Where it goes, from the bar down, laid out at `y`.
    nonisolated func place(laidOutAt y: CGFloat) -> CGFloat {
        // Where it is on its way to where the scroll has jumped.
        let y = y + moved - shown
        switch part {
        case .title:
            return arriving(from: from.map { $0 - header }, to: y)
        case .chart:
            // Down from under the bar; under a title that shows, it only fades.
            return y > 0 ? y : y - (1 - charted) * chart
        case .list:
            // Pushed down by the chart as it comes in.
            return arriving(from: from, to: y - chart + gap) + charted * (chart - gap)
        }
    }

    private nonisolated func arriving(from: CGFloat?, to end: CGFloat) -> CGFloat {
        from.map { $0 + (end - $0) * arrived } ?? end
    }

    /// How far the title, drawn at `y`, has gone under the bar, blurring and fading as it goes, as
    /// `fadesUnderBar(_:within:)` has it.
    private nonisolated func under(at y: CGFloat) -> CGFloat {
        guard part == .title else { return 0 }
        return min(max(-y / max(header, 1), 0), 1)
    }

    private nonisolated func opacity(laidOutAt y: CGFloat) -> CGFloat {
        switch part {
        // The workout's own shows until the chart is down over it, and this one takes its place
        // out of sight above, or with VoiceOver, in sight.
        case .title: from == nil || arrived >= 1 ? 1 : y < 0 ? 0 : arrived
        case .chart: min(max(charted * 2, 0), 1)
        case .list: 1
        }
    }
}

/// Shown until the list has arrived after Finish, and gone at once then, when nothing it covers is
/// left.
struct UntilArrived: ViewModifier, Animatable {
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        content.opacity(progress < 1 ? 1 : 0)
    }
}
