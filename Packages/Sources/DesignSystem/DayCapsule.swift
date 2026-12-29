#if os(iOS)
import SwiftUI

/// A day on a capsule (`FinishedDay`): when a workout comes up next, in the words Routine's and
/// Workouts' rows give it (`WorkoutRow.Next`), or the day a finished one was; and, where it
/// `opensMenu`, a small chevron, as a filter's button is drawn (`FilterLabel`). New words roll in
/// whole as a row's day line
/// does (`rollsWords(on:)`), inside the capsule, which resizes to them on the same beat: what
/// shows that Add to routine took. With Reduce Motion they crossfade. At the accessibility sizes,
/// where the words can be wider than the screen, they take a second line, then shrink.
struct DayCapsule: View {
    /// What it says, and in what: a change of any of it is one change.
    struct Face: Hashable {
        let words: String
        let weight: Font.Weight
        let ink: ColorToken
        let fill: ColorToken

        /// When a workout comes up next.
        init(_ next: WorkoutRow.Next) {
            words = next.words
            weight = next.weight
            ink = Self.color(of: next)
            fill = .pill
        }

        /// "Today" green and "Done today" purple, as a row's line is; a day and "Not scheduled"
        /// white, as a filter's button reads, since a row's grays on a capsule read as a button
        /// switched off (2026-12-03).
        static func color(of next: WorkoutRow.Next) -> ColorToken {
            switch next {
            case .up, .doneToday: next.color
            case .coming, .notScheduled: .textPrimary
            }
        }

        /// The day a finished one was, in purple.
        init(done day: String) {
            words = day
            weight = .semibold
            ink = .background
            fill = .done
        }
    }

    let face: Face
    var opensMenu = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Small enough for the longest words, "Wednesday, Dec 16", on the narrowest iPhone.
    private static let smallestScale = 0.55
    /// Half its height on one line, a capsule's; on two, the same corners, clear of the words.
    @ScaledMetric(relativeTo: .subheadline) private var corner: CGFloat = 16

    var body: some View {
        HStack(spacing: Spacing.xs) {
            ZStack {
                Text(face.words)
                    .fontWeight(face.weight)
                    .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                    .minimumScaleFactor(Self.smallestScale)
                    .fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: true)
                    .rollsWords(on: face, reduceMotion: reduceMotion)
            }
            if opensMenu {
                Image(systemName: "chevron.down")
                    .imageScale(.small)
                    .fontWeight(.semibold)
                    .accessibilityHidden(true)
            }
        }
        .font(.ppRowDetail)
        .foregroundStyle(.pp(face.ink))
        .padding(.horizontal, Spacing.md - Spacing.xs)
        // A step slimmer than a filter's capsule, which read heavy beside the equipment's small
        // labels.
        .padding(.vertical, Spacing.xs + Spacing.xxs)
        .background(Color.pp(face.fill))
        // The going words leave inside the capsule, never over what is around it.
        .clipShape(.rect(cornerRadius: corner))
        .animation(reduceMotion ? .fade : .roll, value: face)
    }
}

#Preview {
    VStack(alignment: .leading, spacing: Spacing.md) {
        DayCapsule(face: .init(.up("Today")))
        DayCapsule(face: .init(.coming("Thursday")))
        DayCapsule(face: .init(.doneToday))
        DayCapsule(face: .init(.notScheduled))
        DayCapsule(face: .init(done: "Thu, Dec 24"), opensMenu: false)
    }
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
#endif
