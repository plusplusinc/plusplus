import SwiftUI

/// A workout's row in a subroutine's card (`SubroutineCard`): its name, kept to one line, with
/// its length trailing (`NameAndLength`), and close under it, given one, when it is `next`
/// (`NextLine`). At the accessibility sizes, one column: the name, wrapping, the length, the day.
///
/// With a `place`, it has a grip (`GripRow`). Without one (Shuffle on, or nowhere to move to), the
/// grip goes, the length staying at the trailing edge.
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
        GripRow(hasGrip: place != nil) { words }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(place.map { "\($0), \(title)" } ?? title)
            .accessibilityValue(spoken)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            if dynamicTypeSize.isAccessibilitySize {
                WorkoutNameText(title)
                length.map { LengthText($0) }
            } else {
                NameAndLength(length: length) { WorkoutNameText(title).lineLimit(1) }
            }
            // Fades as the row's room for it opens or closes, on the change's own animation.
            next.map { NextLine($0).transition(.opacity) }
        }
        .padding(.vertical, Spacing.sm + Spacing.xs)
        .frame(minHeight: Touch.minimum)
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
