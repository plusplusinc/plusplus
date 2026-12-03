import SwiftUI

/// A row's card as a new order moves it (`ReorderStack`'s `isRearranging`): `top` follows the
/// row's place on the move's own transaction, frame by frame, and the card is as far up as the
/// row is from both `start`, where it was, and `rest`, its place in the new order, full once it is
/// `RailDrag.settleReach` from either. So it rises as the row leaves and settles as it arrives; a
/// row that stays never lifts. Risen at all, the row draws above the rows at rest, on the well
/// it sits on at rest, so the card is opaque from the first frame and two rows that cross show
/// one over the other, never text through text, however little either has risen. Its fill
/// stays the well's throughout: only the held card's shadow rises with it, so nothing changes
/// color as it moves.
struct RearrangeLift: ViewModifier, Animatable {
    let isOn: Bool
    var top: CGFloat
    let start: CGFloat
    let rest: CGFloat

    nonisolated var animatableData: CGFloat {
        get { top }
        set { top = newValue }
    }

    func body(content: Content) -> some View {
        let lift = isOn ? min(
            abs(top - start) / RailDrag.settleReach,
            abs(top - rest) / RailDrag.settleReach,
            1,
        ) : 0
        content
            .environment(\.onCard, lift)
            .background {
                // Over the well the row sits on, so it is opaque however far it has risen.
                RoundedRectangle(cornerRadius: Radius.key, style: .continuous)
                    .fill(.pp(.well))
                    .shadow(color: .pp(.shadow).opacity(lift), radius: RailDrag.liftedShadow)
                    .padding(.horizontal, -Spacing.sm)
                    .opacity(lift > 0 ? 1 : 0)
            }
            .zIndex(lift > 0 ? 1 : 0)
    }
}

/// A `ReorderStack` row waiting to enter, and entering: waiting, it takes no room and draws
/// nothing; let go, its place opens, pushing the rows below down as far on every frame, as it
/// fades in, both in one move on the change's own animation. With Reduce Motion its place is
/// there at once and it fades in on `.fade`.
struct PlainArrival: ViewModifier {
    let isArriving: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        OpeningSpace(progress: isArriving ? 0 : 1) {
            content
                .opacity(isArriving ? 0 : 1)
                .transaction(value: isArriving) { transaction in
                    if reduceMotion {
                        transaction.animation = .fade
                    }
                }
        }
        .transaction(value: isArriving) { transaction in
            if reduceMotion {
                transaction.animation = nil
            }
        }
    }
}

/// The lines between a stack's places as a rearrangement starts, where the rows' own lines were
/// (`RowLine`, at each row's foot): they stay put and fade quickly, on `.quickChange`, as the
/// rows, their own lines away, start to move.
struct LeavingLines: View {
    let bottoms: [CGFloat]
    @State private var shown = 1.0

    init(at bottoms: [CGFloat]) {
        self.bottoms = bottoms
    }

    var body: some View {
        ZStack(alignment: .top) {
            ForEach(Array(bottoms.enumerated()), id: \.offset) { _, bottom in
                RowLine().offset(y: bottom - 1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .top)
        .opacity(shown)
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(.quickChange) { shown = 0 }
        }
    }
}

extension EnvironmentValues {
    /// Whether a new order's rows are moving to their places (`ReorderStack`'s `isRearranging`):
    /// meanwhile a row leaves off its line, which the stack fades where it was, and its words
    /// that change fade out before the new ones fade in, so no line travels and no two words
    /// overlap.
    @Entry public var isRearranging = false

    /// How far a row is onto a held card, from 0 at rest to 1 on it: on it, it leaves out what
    /// only rows at rest show, such as the line under it, fading them as a rearranging row rises.
    @Entry var onCard: Double = 0
}

/// Row tops a `ReorderStack` records as it draws at rest, read, not observed, so recording them
/// redraws nothing.
final nonisolated class SettledTops<ID: Hashable> {
    var byID: [ID: CGFloat] = [:]
}

/// A plain held card's raised fill and soft shadow.
struct PlainCardFill: View {
    var body: some View {
        RoundedRectangle(cornerRadius: Radius.key, style: .continuous)
            .fill(.pp(.surfaceRaised))
            .shadow(color: .pp(.shadow), radius: RailDrag.liftedShadow)
    }
}
