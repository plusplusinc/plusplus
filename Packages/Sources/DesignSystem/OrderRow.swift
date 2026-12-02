import SwiftUI

/// A row of an order a hold rearranges (`ReorderStack`), such as Routine's workouts: drawn as a
/// Workouts row (`WorkoutRow`), its name kept to one line, with a six-dot grip (`DotGrip`) at its
/// leading edge, as the sign that it moves, then `Spacing.md` before the name, and when it is
/// `next` on the row's last line. Not `isMovable` (Routine's while
/// Shuffle is on), there is no grip: it fades as its room closes, the row sliding to the leading
/// edge, and back; with Reduce Motion, at once. Its name is one line, so the slide can cut or
/// uncut it but never rewraps it. The line under it, as the app's lists draw it, is left off its
/// held card. It sits on a card's own fill (`well`), so a row swiped aside covers what its swipe
/// action draws behind it, as a Workouts row's platter does; on its held card it has none, and
/// the card's raised fill shows.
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
    @Environment(\.isOnCard) private var isOnCard
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        place: Int,
        title: String,
        isMovable: Bool = true,
        next: WorkoutRow.Next? = nil,
        spokenNext: String? = nil,
        shape: WorkoutRow.Shape? = nil,
        spokenShape: String = "",
    ) {
        self.place = place
        self.title = title
        self.isMovable = isMovable
        self.next = next
        self.spokenNext = spokenNext
        self.shape = shape
        self.spokenShape = spokenShape
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 0) {
            if isMovable {
                GripPlace { DotGrip() }
                    .transition(.opacity)
            }
            WorkoutRow(title, shape: shape, next: next, isNameOneLine: true)
        }
        .animation(reduceMotion ? nil : .snappy, value: isMovable)
        .overlay(alignment: .bottom) { RowLine().opacity(isOnCard ? 0 : 1) }
        .background(isOnCard ? Color.clear : Color.pp(.well))
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isMovable ? "\(place), \(title)" : title)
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
            next: .coming("Up Thursday"),
            shape: WorkoutRow.Shape(
                length: "35 min",
                kind: "Strength",
                equipment: ["Kettlebell", "Bench"],
                segments: [("Legs", 0.5), ("Chest", 0.3)],
                more: [0.2],
                fill: 1,
            ),
        ),
        Item(id: 2, title: "Pull", next: .up("Up today"), shape: WorkoutRow.Shape(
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
