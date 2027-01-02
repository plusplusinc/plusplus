import SwiftUI

// How a rail's cards come and go, and the foot of one as it fills.

extension Transaction {
    /// Whether this transaction splits a card, joins two, or puts one in or takes one out where
    /// nothing else on the rail changes, so its cards come and go with the rows they hold.
    /// Otherwise they wait for the rows to pass, as at a workout's Start and End.
    @Entry public var isCardChange = false

    /// The motion of what is around a card's foot, whose own room opens or closes at once.
    @Entry var aroundFoot: Animation?
}

/// A card's head or foot going, as an empty card's do at Start, or coming. What goes fades at
/// once, a head going up with the rows under it (`rise`, its height), so they never pass over its
/// words. What comes is in its place from the first, and fades in once most of the rows' way is
/// behind them; in a change to the cards themselves (`Transaction.isCardChange`), sooner.
struct RailCardFade: Transition {
    var rise: CGFloat = 0

    /// Until the rows that Start's and End's moves carry past are clear of it.
    private static let wait: TimeInterval = 0.25

    func body(content: Content, phase: TransitionPhase) -> some View {
        content
            .transaction { transaction in
                guard !transaction.disablesAnimations else { return }
                transaction.animation = switch (phase, transaction.isCardChange) {
                case (.didDisappear, _): .fadeOut
                case (_, true): .fadeAfterOut
                case (_, false): .fade.delay(Self.wait)
                }
            } body: { view in
                view.opacity(phase.isIdentity ? 1 : 0)
            }
            .offset(y: phase == .didDisappear ? -rise : 0)
    }
}

/// A card's ground, from its head's top to its foot's bottom, across its frame, coming or going as
/// the rows under it make room for the card or close over it, on their own motion: an empty one
/// opens downward from nothing and closes to it, and one split from the card above, or joined to
/// it, is under its rows all the way, its end never past the next card. It is there at once as it
/// comes, and goes last, so those rows are never on the bare screen.
///
/// The transition draws the ground itself: a view on its way out no longer takes a new value from
/// its environment, and stayed at its full height.
struct RailGround: Transition {
    let head: CGRect
    let foot: CGRect

    func body(content: Content, phase: TransitionPhase) -> some View {
        // What the card adds to the rail beside its rows, as far as the rows under it move for it.
        let added = head.height + foot.height + RailCardMetrics.gap
        // One too short for its corners, as an unnamed one in a workout is while its only row is
        // held, doesn't show.
        let isCard = foot.maxY - head.minY > Radius.card
        content
            .overlay {
                GroundShape(
                    top: head.minY,
                    bottom: foot.maxY - (phase.isIdentity ? 0 : added),
                    radius: Radius.card,
                )
                .fill(.pp(.surface))
                .animation(.nudge) { $0.opacity(isCard ? 1 : 0) }
            }
            .transaction { transaction in
                guard !transaction.disablesAnimations else { return }
                transaction.animation = phase == .didDisappear ? .fadeAfterOut : .fadeOut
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
