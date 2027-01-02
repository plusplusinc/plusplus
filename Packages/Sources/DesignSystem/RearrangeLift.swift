import SwiftUI

/// A row's card as a new order moves it (`ReorderStack`'s `isRearranging`): `top` follows the
/// row's place on the move's own transaction, frame by frame, and the card is as far up as the
/// row is from both `start`, where it was, and `rest`, its place in the new order, full once it is
/// `RailDrag.settleReach` from either. So it rises as the row leaves and settles as it arrives; a
/// row that stays never lifts. Risen at all, the row draws above the rows at rest, in the gray of
/// the `Card` it sits on, so it is opaque from the first frame and two rows that cross show
/// one over the other, never text through text, however little either has risen. Its fill
/// stays that gray throughout: only the held card's shadow rises with it, so nothing changes
/// color as it moves.
struct RearrangeLift: ViewModifier, Animatable {
    let isOn: Bool
    var top: CGFloat
    let start: CGFloat
    let rest: CGFloat
    /// Drawn at a moment of the move (`ReorderStack`'s), where the row is laid out at `rest`:
    /// shifted to `top`, where the move has it.
    var isMoment = false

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
            .background {
                // In the card's own gray, so it is opaque however far it has risen.
                RoundedRectangle(cornerRadius: Radius.key, style: .continuous)
                    .fill(.pp(.surface))
                    .shadow(color: .pp(.shadow).opacity(lift), radius: RailDrag.liftedShadow)
                    .padding(.horizontal, -Spacing.sm)
                    .opacity(lift > 0 ? 1 : 0)
            }
            .offset(y: isMoment ? top - rest : 0)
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
        // To its place as far as it has opened, or the last row's words draw over what is under
        // the stack; and to its card's edges, or a row swiped aside runs on over the page.
        .clipShape(RowPlace())
        .transaction(value: isArriving) { transaction in
            if reduceMotion {
                transaction.animation = nil
            }
        }
    }
}

/// A row's place in its card (`Card`): its own height, and across to the card's edges.
private nonisolated struct RowPlace: Shape {
    func path(in rect: CGRect) -> Path {
        Path(rect.insetBy(dx: -Spacing.md, dy: 0))
    }
}

/// The lines between a stack's places as a rearrangement starts, where the rows' own lines were
/// (`RowLine`, at each row's foot): they stay put and fade quickly, on `.quickChange`, as the
/// rows, their own lines away, start to move.
struct LeavingLines: View {
    let bottoms: [CGFloat]
    let isStill: Bool
    @State private var shown: Double

    /// The lines, fading as they appear; `shown`, drawn still at that strength, as a moment of
    /// the move is.
    init(at bottoms: [CGFloat], shown: Double? = nil) {
        self.bottoms = bottoms
        isStill = shown != nil
        _shown = State(initialValue: shown ?? 1)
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
            if !isStill {
                withAnimation(.quickChange) { shown = 0 }
            }
        }
    }
}

extension EnvironmentValues {
    /// Whether a new order's rows are moving to their places (`ReorderStack`'s `isRearranging`):
    /// meanwhile a row leaves off its line, which the stack fades where it was, and its words
    /// that change fade out before the new ones fade in, so no line travels and no two words
    /// overlap.
    @Entry public var isRearranging = false

    /// Whether a row is drawn on a held card: there, it leaves out what only rows at rest show,
    /// such as the line under it and its own fill.
    @Entry var onCard = false

    /// Whether a row is the last a `ReorderStack`, or a card, shows, held or not: the line under
    /// it, where there is one, is not its own but what comes after's.
    @Entry public var isLastRow = false
}

/// Row tops a `ReorderStack` records as it draws at rest, read, not observed, so recording them
/// redraws nothing.
final nonisolated class SettledTops<ID: Hashable> {
    var byID: [ID: CGFloat] = [:]
}

private struct PreviewItem: Identifiable {
    let id: Int
    let title: String

    static let all = ["Push", "Pull", "Legs", "Core"].enumerated().map {
        Self(id: $0.offset + 1, title: $0.element)
    }
}

#Preview("Halfway through a rearrangement") {
    let byID = Dictionary(uniqueKeysWithValues: PreviewItem.all.map { ($0.id, $0) })
    Card {
        ReorderStack(
            [2, 4, 1, 3].compactMap { byID[$0] },
            rearrangingFrom: [1, 2, 3, 4],
            progress: 0.5,
        ) {
            SubroutineRow($0.title, place: $0.id)
        }
    }
    .padding(Spacing.md)
    .frame(maxHeight: .infinity, alignment: .top)
    .background(Color.pp(.background))
}

#Preview("A row waiting to enter, and entered") {
    VStack(spacing: Spacing.md) {
        ForEach([true, false], id: \.self) { isArriving in
            Card {
                ForEach(PreviewItem.all.prefix(3)) { item in
                    SubroutineRow(item.title, place: item.id)
                        .modifier(PlainArrival(isArriving: isArriving && item.id == 2))
                }
            }
        }
    }
    .padding(Spacing.md)
    .frame(maxHeight: .infinity, alignment: .top)
    .background(Color.pp(.background))
}
