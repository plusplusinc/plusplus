import SwiftUI

/// A view going as its room closes over it, for content under it that rises into the room on
/// the same animation: it is cut off from the bottom up, at the edge that content has risen
/// to, as it fades, so the rising content never shows through it. Faded alone, the calendar
/// under an earlier Apple Health card on Log rose through the card's words. Coming in, it
/// runs backward: uncovered from the top down as its room opens.
public struct CutAway: Transition {
    public init() { }

    public func body(content: Content, phase: TransitionPhase) -> some View {
        content
            .clipShape(OpenRoom(openness: phase.isIdentity ? 1 : 0))
            .opacity(phase.isIdentity ? 1 : 0)
    }
}

/// The part of a view its room shows, `openness` of its height from the top down, as wide as the
/// screen; open, everything the view draws, past its own edges too, as a row swiped open runs to
/// the screen's edge.
nonisolated struct OpenRoom: Shape {
    var openness: CGFloat

    var animatableData: CGFloat {
        get { openness }
        set { openness = newValue }
    }

    func path(in rect: CGRect) -> Path {
        guard openness < 1 else { return Path(rect.insetBy(dx: -Self.past, dy: -Self.past)) }
        let shown = CGRect(
            x: rect.minX,
            y: rect.minY,
            width: rect.width,
            height: rect.height * max(openness, 0),
        )
        return Path(shown.insetBy(dx: -Spacing.md, dy: 0))
    }

    /// Farther than anything on a screen is drawn past its own edges.
    private static let past: CGFloat = 10000
}

extension Transition where Self == CutAway {
    /// `.transition(.cutAway)`.
    public static var cutAway: CutAway {
        CutAway()
    }
}

extension Animation {
    /// A card's room closing with Reduce Motion, for a card that leaves for good: what it moves
    /// holds still while the card fades on `.fade` (give the card's transition that animation,
    /// `AnyTransition.fade`), then is where it goes in one step, so nothing slides and nothing
    /// shows through the card. Its own end, not a timer, so the step lands with the fade's.
    public static let afterCardCrossfade = Animation(HoldThenStep(duration: Motion.fade))

    /// As `afterCardCrossfade`, where something else can take the card's place
    /// (`AnyTransition.fadeThrough`): what goes does so on `.fadeOut`, and the step lands between
    /// the two, with neither showing.
    public static let afterFadeOut = Animation(HoldThenStep(duration: Motion.fade / 2))

    /// A card's room, or a row's, closing as it leaves for good, by
    /// `AnyTransition.cardLeaving(reduceMotion:)`.
    public static func cardLeaving(reduceMotion: Bool) -> Animation {
        reduceMotion ? .afterCardCrossfade : .snappy
    }
}

extension AnyTransition {
    /// A fade on `Animation.fade`: a card, or a row on one, coming or going with Reduce Motion,
    /// in place of its `.snappy` move, as Void's row in Settings and Log's Apple Health card do.
    public static var fade: AnyTransition {
        .opacity.animation(.fade)
    }

    /// A card, or a row, leaving for good: cut off by what rises into its room (`CutAway`), or
    /// with Reduce Motion fading where it is. Its room closes on
    /// `Animation.cardLeaving(reduceMotion:)`.
    public static func cardLeaving(reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .fade : AnyTransition(.cutAway)
    }

    /// Words, or a number, turning into others in their place: the old are nearly gone as the new
    /// come, so the two are never read together and the place is never blank.
    public static var swap: AnyTransition {
        .asymmetric(
            insertion: .opacity.animation(.quickChange.delay(Motion.quickChange / 2)),
            removal: .opacity.animation(.quickChange),
        )
    }
}

/// No change for `duration`, then the whole change at once.
private struct HoldThenStep: CustomAnimation {
    let duration: TimeInterval

    func animate<V: VectorArithmetic>(
        value _: V,
        time: TimeInterval,
        context _: inout AnimationContext<V>,
    ) -> V? {
        time < duration ? .zero : nil
    }
}
