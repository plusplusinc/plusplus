import SwiftUI

/// When a workout is next (`WorkoutRow.Next`), on a line of its own at a row's leading edge, as
/// wide as the row, whose words roll to new ones as they change (`rollsWords(on:)`).
struct NextLine: View {
    private let next: WorkoutRow.Next
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ next: WorkoutRow.Next) {
        self.next = next
    }

    var body: some View {
        // The words roll to new ones, whole, their color with them, at a day's tap, a
        // finish, or as a new order moves the row.
        ZStack(alignment: .leading) {
            Text(next.words)
                .font(.ppRowDetail.weight(next.weight))
                .foregroundStyle(.pp(next.color))
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                .rollsWords(on: next, reduceMotion: reduceMotion)
        }
        // In its own line, as a counter turns: never over the words above. The row's
        // width, so a longer going word isn't cut at the shorter one's end.
        .frame(maxWidth: .infinity, alignment: .leading)
        .clipped()
    }
}

#Preview {
    VStack(spacing: Spacing.sm) {
        NextLine(.up("Today"))
        NextLine(.coming("Thursday"))
        NextLine(.doneToday)
    }
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
