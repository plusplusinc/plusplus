#if os(iOS)
import SwiftUI

/// The workout screen's button under the workout's name, its equipment beside it: when it comes up
/// next,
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

    /// The capsule drawn, without its touch room. Its chevron points down, or, where it
    /// `leadsOn` to another screen, right.
    static func capsule(_ next: WorkoutRow.Next, leadsOn: Bool = false) -> some View {
        NextCapsule(next: next, leadsOn: leadsOn)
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

/// The menu's capsule: its words and a chevron. New words roll in whole as a row's day line
/// does (`rollsWords(on:)`), inside the capsule, which resizes to them on the same beat: what
/// shows that Add to routine took. With Reduce Motion they crossfade. At the accessibility sizes,
/// where the words can be wider than the screen, they take a second line, then shrink.
private struct NextCapsule: View {
    let next: WorkoutRow.Next
    let leadsOn: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Small enough for the longest words, "Wednesday, Dec 16", on the narrowest iPhone.
    private static let smallestScale = 0.55
    /// Half its height on one line, a capsule's; on two, the same corners, clear of the words.
    @ScaledMetric(relativeTo: .subheadline) private var corner: CGFloat = 16

    var body: some View {
        HStack(spacing: Spacing.xs) {
            ZStack {
                Text(next.words)
                    .fontWeight(next.weight)
                    .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                    .minimumScaleFactor(Self.smallestScale)
                    .fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: true)
                    .rollsWords(on: next, reduceMotion: reduceMotion)
            }
            Image(systemName: "chevron.down")
                .imageScale(.small)
                .fontWeight(.semibold)
                // Turned, not another symbol, so it turns where it is.
                .rotationEffect(leadsOn ? .degrees(-90) : .zero)
                .accessibilityHidden(true)
        }
        .font(.ppRowDetail)
        .foregroundStyle(.pp(NextMenu.color(of: next)))
        .padding(.horizontal, Spacing.md - Spacing.xs)
        // A step slimmer than a filter's capsule, which read heavy beside the equipment's small
        // labels.
        .padding(.vertical, Spacing.xs + Spacing.xxs)
        .background(Color.pp(.pill))
        // The going words leave inside the capsule, never over what is around it.
        .clipShape(.rect(cornerRadius: corner))
        .animation(reduceMotion ? .fade : .roll, value: next)
    }
}

extension EdgeInsets {
    var negated: EdgeInsets {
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
