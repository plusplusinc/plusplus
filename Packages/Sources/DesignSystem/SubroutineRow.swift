import SwiftUI

/// A workout's row in a subroutine's card (`SubroutineCard`): a Workouts row (`WorkoutRow`), its
/// name kept to one line, with when it is `next` last.
///
/// With a `place`, a six-dot grip (`DotGrip`) at its leading edge is the sign that it moves.
/// Without one (Shuffle on), the grip fades as its room closes, and back, on `.railChange`
/// (`GripRoom`). The bar's column keeps the width it has beside the grip either way
/// (`WorkoutRow`'s `columnInset`), so the name, bar, and muscle words slide with the leading edge
/// as one, and the length, kind, and equipment stay at the trailing edge; with Reduce Motion, at
/// once.
///
/// A hold can move it (`ReorderStack`), so it draws as such a row does: the line under it is left
/// off its held card, and off every row while a new order moves them, back on `.fade` once they
/// have landed, and off the last, whose line is the card's (`SubroutineCard`); it sits on the
/// card's own fill, so a row swiped aside covers what its swipe draws behind it, but has none on
/// its held card, whose raised fill shows.
///
/// VoiceOver reads it as one element: its `place`, where it can move, and name, then when it is
/// next and its shape.
public struct SubroutineRow: View {
    private let title: String
    private let place: Int?
    private let next: WorkoutRow.Next?
    private let spokenNext: String?
    private let shape: WorkoutRow.Shape?
    private let spokenShape: String?
    /// The grip's room, measured: what the row's bar column leaves out while the grip is gone.
    @State private var gripRoom: CGFloat = 0
    @Environment(\.onCard) private var onCard
    @Environment(\.isLastRow) private var isLast
    @Environment(\.isRearranging) private var isRearranging
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `place` is its number in an order a hold rearranges, nil where the order does nothing.
    /// `spokenNext` is what VoiceOver reads in place of `next`, and `spokenShape` for `shape`.
    public init(
        _ title: String,
        place: Int? = nil,
        next: WorkoutRow.Next? = nil,
        spokenNext: String? = nil,
        shape: WorkoutRow.Shape? = nil,
        spokenShape: String? = nil,
    ) {
        self.title = title
        self.place = place
        self.next = next
        self.spokenNext = spokenNext
        self.shape = shape
        self.spokenShape = spokenShape
    }

    public var body: some View {
        GripRoom(shown: place == nil ? 0 : 1) {
            DotGrip()
                .opacity(place == nil ? 0 : 1)
                .onGeometryChange(for: CGFloat.self, of: \.size.width) {
                    gripRoom = $0 + Spacing.md
                }
            WorkoutRow(
                title,
                shape: shape,
                next: next,
                isNameOneLine: true,
                columnInset: place == nil ? gripRoom : 0,
            )
        }
        .animation(reduceMotion ? nil : .railChange, value: place == nil)
        .overlay(alignment: .bottom) {
            RowLine()
                .opacity(isRearranging || onCard || isLast ? 0 : 1)
                // Away at once as a new order starts to move, the stack fading the lines where
                // they were.
                .animation(isRearranging ? nil : .fade, value: isRearranging)
        }
        .background(Color.pp(.well).opacity(onCard ? 0 : 1))
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(place.map { "\($0), \(title)" } ?? title)
        .accessibilityValue(
            [spokenNext ?? next?.words, spokenShape].compactMap(\.self).joined(separator: ", "),
        )
    }
}

#Preview {
    Card {
        SubroutineRow("Easy run", place: 1, next: .up("Today"), shape: .init(
            length: "30 min",
            kind: "Cardio",
            equipment: [],
            segments: [("Legs", 1)],
            fill: 1,
        ))
        SubroutineRow("Foundation builder", next: .coming("Thursday"), shape: .init(
            length: "5 min",
            kind: "Mobility",
            equipment: ["Mat"],
            segments: [("Back", 0.6), ("Legs", 0.4)],
            fill: 0.2,
        ))
        SubroutineRow("New workout")
    }
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
