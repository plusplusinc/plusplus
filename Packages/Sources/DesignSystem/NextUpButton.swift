#if os(iOS)
import SwiftUI

/// A finished workout's way to the workout itself, under its day (`FinishedDay`): when it comes
/// up next, in the words and the capsule the workout's own button has (`NextMenu`), its chevron
/// leading on rather than down, since it goes to the workout and opens no menu. VoiceOver reads
/// "Next up" before the day, since the day alone doesn't say what it is of. As the page turns into
/// the workout, it becomes that button (`opensMenu`).
public struct NextUpButton: View {
    private let next: WorkoutRow.Next
    private let spoken: String
    private let opensMenu: Bool
    private let action: () -> Void

    public init(
        _ next: WorkoutRow.Next,
        spoken: String,
        opensMenu: Bool = false,
        action: @escaping () -> Void,
    ) {
        self.next = next
        self.spoken = spoken
        self.opensMenu = opensMenu
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            NextMenu.capsule(next, leadsOn: !opensMenu)
                .padding(NextMenu.touchOutset)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        // The touch room, given back to the layout.
        .padding(NextMenu.touchOutset.negated)
        .accessibilityLabel(spoken)
        .accessibilityHint("Opens the workout")
        .accessibilityIdentifier("finished.nextUp")
    }
}

#Preview {
    VStack(alignment: .leading, spacing: Spacing.sm) {
        DayAndLength(length: "42 min") { FinishedDay(day: "Thu, Dec 24", spoken: "") }
        NextUpButton(.coming("Thursday, 6:00 PM"), spoken: "") { }
        NextUpButton(.notScheduled, spoken: "") { }
    }
    .padding()
    .background(Color.pp(.background))
}
#endif
