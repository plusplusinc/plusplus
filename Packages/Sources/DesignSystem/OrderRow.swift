import SwiftUI

/// A row of an order a hold rearranges (`ReorderStack`), such as Routine's workouts: drawn as a
/// Workouts row (`WorkoutRow`), its name kept to one line, with a six-dot grip (`DotGrip`) at its
/// leading edge, as the sign that it moves, then `Spacing.md` before the name, and when it is
/// `next` on the row's last line. Not `isMovable` (Routine's while
/// Shuffle is on), there is no grip: it fades as its room closes, and back, in one `.railChange`
/// move (`GripRoom`), laid out afresh on every frame. The bar's column keeps the width it has
/// beside the grip either way (`WorkoutRow`'s `columnInset`), so the name, bar, and muscle words
/// slide with the leading edge as one, the length, kind, and equipment stay at the trailing
/// edge, and only the room between them changes; with Reduce Motion, at once. Its name is one
/// line, so the slide can cut or uncut it but never rewraps it. The line under it, as the app's
/// lists draw it, is left off its held card, off the last row (`hasLine`), whose line its
/// list draws, and off every row while a new order moves them (`isRearranging`). It sits on a
/// card's own fill (`well`), so a row swiped aside covers what its swipe
/// action draws behind it, as a Workouts row's platter does; on its held card it has none, and
/// the card's raised fill shows (`onCard`). A row rising onto a card as a new order moves it
/// keeps its fill, the same well that card is filled with (`RearrangeLift`).
///
/// VoiceOver reads it as one element: its place, while it moves, and name, then `spokenNext` or
/// `next`'s words, and `spokenShape`.
public struct OrderRow: View {
    private let place: Int
    private let title: String
    private let isMovable: Bool
    private let next: WorkoutRow.Next?
    private let spokenNext: String?
    private let shape: WorkoutRow.Shape?
    private let spokenShape: String
    /// Whether the line under it shows: not under the last, whose line its list draws.
    private let hasLine: Bool
    /// The grip's room, measured: what the row's bar column leaves out while the grip is gone.
    @State private var gripRoom: CGFloat = 0
    @Environment(\.onCard) private var onCard
    @Environment(\.isRearranging) private var isRearranging
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        place: Int,
        title: String,
        isMovable: Bool = true,
        next: WorkoutRow.Next? = nil,
        spokenNext: String? = nil,
        shape: WorkoutRow.Shape? = nil,
        spokenShape: String = "",
        hasLine: Bool = true,
    ) {
        self.hasLine = hasLine
        self.place = place
        self.title = title
        self.isMovable = isMovable
        self.next = next
        self.spokenNext = spokenNext
        self.shape = shape
        self.spokenShape = spokenShape
    }

    public var body: some View {
        GripRoom(shown: isMovable ? 1 : 0) {
            GripPlace { DotGrip() }
                .opacity(isMovable ? 1 : 0)
                .onGeometryChange(for: CGFloat.self, of: \.size.width) { gripRoom = $0 }
            // Its column stays the width it has beside the grip, grip or none.
            WorkoutRow(
                title,
                shape: shape,
                next: next,
                isNameOneLine: true,
                columnInset: isMovable ? 0 : gripRoom,
            )
        }
        .animation(reduceMotion ? nil : .railChange, value: isMovable)
        .overlay(alignment: .bottom) {
            RowLine()
                .opacity(hasLine && !isRearranging && !onCard ? 1 : 0)
                // Away at once as a new order starts to move, the stack fading the lines where
                // they were, and back on `.fade` once the rows have landed.
                .animation(isRearranging ? nil : .fade, value: isRearranging)
        }
        .background(Color.pp(.well).opacity(onCard ? 0 : 1))
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isMovable ? "\(place), \(title)" : title)
        .voiceControlNames(title)
        .accessibilityValue(spoken)
    }

    private var spoken: String {
        [spokenNext ?? next?.words, spokenShape.isEmpty ? nil : spokenShape].compactMap(\.self)
            .joined(separator: ", ")
    }
}

/// An `OrderRow`'s grip's place, holding `mark` centered where the grip is, and `Spacing.md`
/// after it: what lines a list's last row, such as Routine's "Add workout" with its +, up with
/// the names above it. A mark wider than the grip reaches past it on both sides, its center on
/// the grip's.
public struct GripPlace<Mark: View>: View {
    private let mark: Mark

    public init(@ViewBuilder mark: () -> Mark) {
        self.mark = mark()
    }

    public var body: some View {
        DotGrip()
            .hidden()
            .overlay { mark }
            .padding(.trailing, Spacing.md)
    }
}

/// An `OrderRow`'s grip and row: the grip at the leading edge, centered on the row's height, and
/// the row after `shown` of the grip's width, given the rest. `shown` animates, so as the grip's
/// room opens or closes the row is laid out afresh at its width on every frame, its parts
/// placed by one layout, not each moved from where it was to where it ends on its own.
struct GripRoom: Layout {
    var shown: Double

    var animatableData: Double {
        get { shown }
        set { shown = newValue }
    }

    private func room(_ subviews: Subviews) -> CGFloat {
        subviews[0].sizeThatFits(.unspecified).width * shown
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let room = room(subviews)
        let row = subviews[1].sizeThatFits(ProposedViewSize(
            width: proposal.width.map { max(0, $0 - room) },
            height: nil,
        ))
        let grip = subviews[0].sizeThatFits(.unspecified)
        return CGSize(
            width: proposal.width ?? row.width + room,
            height: max(row.height, grip.height),
        )
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        let room = room(subviews)
        subviews[0].place(
            at: CGPoint(x: bounds.minX, y: bounds.midY),
            anchor: .leading,
            proposal: .unspecified,
        )
        subviews[1].place(
            at: CGPoint(x: bounds.minX + room, y: bounds.midY),
            anchor: .leading,
            proposal: ProposedViewSize(width: max(0, bounds.width - room), height: nil),
        )
    }
}

#Preview {
    struct Item: Identifiable {
        let id: Int
        let title: String
        let next: WorkoutRow.Next
        let shape: WorkoutRow.Shape
    }
    let items = [
        Item(
            id: 1,
            title: "Don\u{2019}t feel like an old man yet",
            next: .coming("Thursday"),
            shape: WorkoutRow.Shape(
                length: "35 min",
                kind: "Strength",
                equipment: ["Kettlebell", "Bench"],
                segments: [("Legs", 0.5), ("Chest", 0.3)],
                more: [0.2],
                fill: 1,
            ),
        ),
        Item(id: 2, title: "Pull", next: .up("Today"), shape: WorkoutRow.Shape(
            length: "20 min",
            kind: "Strength",
            equipment: ["Pull-up bar"],
            segments: [("Back", 0.7), ("Biceps", 0.3)],
            fill: 0.6,
        )),
    ]
    return Card("Workouts") {
        ReorderStack(items, onMove: { _ in }, row: { item in
            OrderRow(
                place: item.id,
                title: item.title,
                next: item.next,
                shape: item.shape,
            )
        })
    }
    .padding(.horizontal, Spacing.md)
    .frame(maxHeight: .infinity, alignment: .top)
    .background(Color.pp(.background))
}
