import SwiftUI

/// A workout's row in a subroutine's card (`SubroutineCard`): its name, kept to one line, with
/// its length trailing (`NameAndLength`), and close under it, given one, when it is `next`
/// (`NextLine`). At the accessibility sizes, one column: the name, wrapping, the length, the day.
///
/// With a `place`, a six-dot grip (`DotGrip`) at its leading edge is the sign that it moves.
/// Without one (Shuffle on), the grip fades as its room closes, and back, on `.railChange`
/// (`GripRoom`), the length staying at the trailing edge; with Reduce Motion, at once.
///
/// A hold can move it (`ReorderStack`), so it draws as such a row does: the line under it is left
/// off its held card, and off every row while a new order moves them, back on `.fade` once they
/// have landed, and off the last, whose line is the card's (`SubroutineCard`); it sits on the
/// card's own fill, so a row swiped aside covers what its swipe draws behind it, but has none on
/// its held card, whose raised fill shows.
///
/// VoiceOver reads it as one element: its `place`, where it can move, and name, then when it is
/// next and its length.
public struct SubroutineRow: View {
    private let title: String
    private let place: Int?
    private let length: String?
    private let spokenLength: String?
    private let next: WorkoutRow.Next?
    private let spokenNext: String?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.onCard) private var onCard
    @Environment(\.isLastRow) private var isLast
    @Environment(\.isRearranging) private var isRearranging
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `place` is its number in an order a hold rearranges, nil where the order does nothing.
    /// `spokenLength` and `spokenNext` are what VoiceOver reads in place of `length` and `next`.
    public init(
        _ title: String,
        place: Int? = nil,
        length: String? = nil,
        spokenLength: String? = nil,
        next: WorkoutRow.Next? = nil,
        spokenNext: String? = nil,
    ) {
        self.title = title
        self.place = place
        self.length = length
        self.spokenLength = spokenLength
        self.next = next
        self.spokenNext = spokenNext
    }

    public var body: some View {
        GripRoom(shown: place == nil ? 0 : 1) {
            DotGrip().opacity(place == nil ? 0 : 1)
            words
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
        .accessibilityValue(spoken)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            if dynamicTypeSize.isAccessibilitySize {
                name
                length.map { LengthText($0) }
            } else {
                NameAndLength(length: length) { name.lineLimit(1) }
            }
            // Fades as the row's room for it opens or closes, on the change's own animation.
            next.map { NextLine($0).transition(.opacity) }
        }
        .padding(.vertical, Spacing.sm + Spacing.xs)
        .frame(minHeight: Touch.minimum)
    }

    private var name: some View {
        Text(title)
            .font(.ppWorkoutName)
            .foregroundStyle(.pp(.textPrimary))
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var spoken: String {
        [spokenNext ?? next?.words, spokenLength ?? length].compactMap(\.self)
            .joined(separator: ", ")
    }
}

#Preview {
    Card {
        SubroutineRow("Easy run", place: 1, length: "30 min", next: .up("Today"))
        SubroutineRow("Intervals", place: 2, length: "20 min", next: .coming("Thursday"))
        SubroutineRow("Foundation builder", length: "5 min")
        SubroutineRow("New workout")
    }
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
