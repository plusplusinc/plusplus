import SwiftUI

/// The two parts of a `FinishedList`, from its top.
nonisolated enum FinishedPart {
    case title
    case list
}

/// How far a finished workout's list has come from the workout: from 0, the rows where the workout
/// had them with nothing open, to 1.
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
/// is worked out as the scroll view scrolls (`visualEffect`), with no state of the screen's
/// changing.
struct FinishedPlacing: ViewModifier, Animatable {
    let part: FinishedPart
    /// How tall the title is, with the room around it.
    let header: CGFloat
    let moved: CGFloat
    let from: CGFloat?
    var shown: CGFloat
    var arrived: CGFloat

    init(
        _ part: FinishedPart,
        header: CGFloat,
        moved: CGFloat,
        lift: CGFloat = 0,
        arrival: FinishedArrival,
    ) {
        self.part = part
        self.header = header
        self.moved = moved
        from = arrival.from
        shown = moved - lift
        arrived = arrival.progress
    }

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(shown, arrived) }
        set { (shown, arrived) = (newValue.first, newValue.second) }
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
        let end = y + moved - shown
        guard let from else { return end }
        let start = part == .title ? from - header : from
        return start + (end - start) * arrived
    }

    /// How far the title, drawn at `y`, has gone under the bar, blurring and fading as it goes, as
    /// `fadesUnderBar(_:within:)` has it.
    private nonisolated func under(at y: CGFloat) -> CGFloat {
        guard part == .title else { return 0 }
        return min(max(-y / max(header, 1), 0), 1)
    }

    /// The workout's own title shows until this one takes its place, out of sight above, or with
    /// VoiceOver, in sight.
    private nonisolated func opacity(laidOutAt y: CGFloat) -> CGFloat {
        guard part == .title, from != nil, arrived < 1 else { return 1 }
        return y < 0 ? 0 : arrived
    }
}
