import SwiftUI

// How a rail's cards come and go, and the foot of one as it fills.

extension Transaction {
    /// Whether this transaction splits a card, joins two, or puts one in or takes one out where
    /// nothing else on the rail changes, so its cards come and go with the rows they hold.
    /// Otherwise they wait for the rows to pass, as at a workout's Start and End.
    @Entry public var isCardChange = false
}

/// A card's head, foot, or ground going, as an empty card's do at Start, or coming. Each fades
/// where it was or will be, as the rows below move over it or off it, so it goes before they
/// reach it and comes once most of their way is behind them: crossfaded, their words print over
/// each other.
///
/// In a change to the cards themselves (`Transaction.isCardChange`) nothing waits so long. A ground
/// is under rows that were on one before and will be after: it comes almost at once and goes last,
/// so they are never on the bare screen while the ground beside it grows or shrinks on their own
/// motion.
struct RailCardFade: Transition {
    var isGround = false

    func body(content: Content, phase: TransitionPhase) -> some View {
        content.transaction { transaction in
            guard !transaction.disablesAnimations else { return }
            transaction.animation = switch (phase, transaction.isCardChange) {
            case (.didDisappear, true): isGround ? .fade.delay(0.1) : .fadeOut
            case (.didDisappear, false): .fadeOut
            case (_, true): isGround ? .fadeOut : .fadeAfterOut
            case (_, false): .fade.delay(0.25)
            }
        } body: { view in
            view.opacity(phase.isIdentity ? 1 : 0)
        }
    }
}

/// What an empty card holds, over the card's room under its rows: in a card with rows, it takes no
/// room. It sits on the card's bottom room either way, so as it comes and goes while a row takes
/// its place, or leaves it, and the card stays as tall, it stays where it is.
struct CardFootLayout: Layout {
    /// How much of its room it takes: 1 in an empty card, 0 in one with rows, and between them
    /// only as an added row enters, whose own place opens as this one closes.
    var openness: CGFloat

    var animatableData: CGFloat {
        get { openness }
        set { openness = newValue }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let empty = subviews.first?.sizeThatFits(offer(proposal.width)) ?? .zero
        return CGSize(
            width: proposal.width ?? empty.width,
            height: empty.height * openness + RailCardMetrics.bottom,
        )
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        subviews.first?.place(
            at: CGPoint(x: bounds.minX, y: bounds.maxY - RailCardMetrics.bottom),
            anchor: .bottomLeading,
            proposal: offer(bounds.width),
        )
    }

    private func offer(_ width: CGFloat?) -> ProposedViewSize {
        ProposedViewSize(width: width, height: nil)
    }
}
