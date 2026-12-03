#if os(iOS)
import SwiftUI

/// The workout screen's button under the workout's name and equipment: when it comes up next,
/// in the words Routine's and Workouts' rows give it (`WorkoutRow.Next`): "Today" in
/// green and "Done today" in purple, as theirs, a day and "Not scheduled" in white
/// (`color(of:)`), on a capsule
/// with a small chevron, as a filter's button is drawn (`FilterLabel`), so it reads as opening
/// something. A tap opens the system's menu
/// with one item, `item`: Add to routine for a workout not in the routine's order, View routine
/// for one in it. It takes touches `touchOutset` beyond its capsule, down toward what is
/// under it and up into the gap above, without taking that room from the layout, so nothing
/// near it moves. VoiceOver reads `spoken`, as a pop-up button, so it hears that it opens a menu.
public struct NextMenu: View {
    /// The menu's one item.
    public enum Item: Equatable, Sendable {
        case addToRoutine
        case viewRoutine

        var title: String {
            switch self {
            case .addToRoutine: "Add to routine"
            case .viewRoutine: "View routine"
            }
        }

        var systemImage: String {
            switch self {
            case .addToRoutine: "calendar.badge.plus"
            case .viewRoutine: "calendar"
            }
        }
    }

    let next: WorkoutRow.Next
    let spoken: String
    let item: Item
    let action: () -> Void

    /// How far past its words the line takes touches: up only as far as the gap to the name, so
    /// a tap on the name still edits it, and down and trailing a little more.
    static let touchOutset = EdgeInsets(
        top: Spacing.sm,
        leading: Spacing.sm,
        bottom: Spacing.md,
        trailing: Spacing.md,
    )

    public init(
        _ next: WorkoutRow.Next,
        spoken: String,
        item: Item,
        action: @escaping () -> Void,
    ) {
        self.next = next
        self.spoken = spoken
        self.item = item
        self.action = action
    }

    /// The words' and the chevron's color: "Today" green and "Done today" purple, as a row's
    /// line is; a day and "Not scheduled" white, as a filter's button reads, since a row's
    /// grays on a capsule read as a button switched off (2026-12-03).
    static func color(of next: WorkoutRow.Next) -> ColorToken {
        switch next {
        case .up, .doneToday: next.color
        case .coming, .notScheduled: .textPrimary
        }
    }

    /// The capsule drawn, without its touch room.
    static func capsule(_ next: WorkoutRow.Next) -> some View {
        HStack(spacing: Spacing.xs) {
            // One `Text` whose words change, so a new line replaces the old in place.
            Text(next.words)
            Image(systemName: "chevron.down")
                .imageScale(.small)
                .fontWeight(.semibold)
                .accessibilityHidden(true)
        }
        .font(.ppRowDetail)
        .foregroundStyle(.pp(color(of: next)))
        .padding(.horizontal, Spacing.md - Spacing.xs)
        // As tall as a small capsule elsewhere (`Capsules`): a step slimmer than a filter's,
        // which read heavy beside the equipment's small labels.
        .padding(.vertical, Spacing.xs + Spacing.xxs)
        .background(Color.pp(.pill), in: .capsule)
    }

    public var body: some View {
        Menu {
            Button(item.title, systemImage: item.systemImage, action: action)
                .accessibilityIdentifier("next.menu.item")
        } label: {
            Self.capsule(next)
                .padding(Self.touchOutset)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        // The touch room, given back to the layout.
        .padding(Self.touchOutset.negated)
        // A menu reads as a pop-up button, which says it opens one.
        .accessibilityLabel(spoken)
    }
}

extension EdgeInsets {
    fileprivate var negated: EdgeInsets {
        EdgeInsets(top: -top, leading: -leading, bottom: -bottom, trailing: -trailing)
    }
}

#Preview {
    VStack(alignment: .leading, spacing: Spacing.md) {
        NextMenu(.up("Today"), spoken: "Up today", item: .viewRoutine) { }
        NextMenu(.coming("Thursday"), spoken: "Up Thursday", item: .viewRoutine) { }
        NextMenu(.doneToday, spoken: "Done today", item: .viewRoutine) { }
        NextMenu(.notScheduled, spoken: "Not scheduled", item: .addToRoutine) { }
    }
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
#endif
