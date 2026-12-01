import SwiftUI

/// A row of an order a hold rearranges (`ReorderStack`), such as Routine's workouts: its place in
/// SF Mono in the rail column, where a rail row's node is, then its name, and under the name, if
/// any, its line, green while `isUp`, gray otherwise; and, given `grip`, that SF Symbol trailing,
/// in gray. Inset above and below as a Workouts row is, so a row with its line has the room
/// that list's two-line rows have, its name and line as close as a rail row's title and detail.
/// The line under it, as the app's lists draw it, is left off its held card.
///
/// VoiceOver reads it as one element: its place, name, and line.
public struct OrderRow: View {
    private let place: Int
    private let title: String
    private let line: String?
    private let isUp: Bool
    private let grip: String?
    @Environment(\.isOnCard) private var isOnCard

    public init(
        place: Int,
        title: String,
        line: String? = nil,
        isUp: Bool = false,
        grip: String? = nil,
    ) {
        self.place = place
        self.title = title
        self.line = line
        self.isUp = isUp
        self.grip = grip
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            PlaceColumn {
                Text("\(place)")
                    .font(.ppRowDetailNumber)
                    .foregroundStyle(.pp(.textSecondary))
            }
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(title)
                    .font(.ppWorkoutName)
                    .foregroundStyle(.pp(.textPrimary))
                if let line {
                    Text(line)
                        .font(.ppRowDetail)
                        .foregroundStyle(.pp(isUp ? .accent : .textSecondary))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let grip {
                Image(systemName: grip)
                    .foregroundStyle(.pp(.textSecondary))
                    .accessibilityHidden(true)
            }
        }
        .padding(.trailing, Spacing.md)
        .padding(.vertical, Spacing.md)
        .overlay(alignment: .bottom) { RowLine().opacity(isOnCard ? 0 : 1) }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    struct Item: Identifiable {
        let id: Int
        let title: String
        var line: String?
    }
    let items = [
        Item(id: 1, title: "Push"),
        Item(id: 2, title: "Pull", line: "Up next, since Tuesday"),
        Item(id: 3, title: "Legs"),
    ]
    return ReorderStack(items, onMove: { _ in }, row: { item in
        OrderRow(place: item.id, title: item.title, line: item.line, isUp: item.line != nil)
    })
    .padding(.horizontal, Spacing.md)
    .frame(maxHeight: .infinity, alignment: .top)
    .background(Color.pp(.background))
}
