import ActivityKit
import SwiftUI
import WidgetKit

/// The workout's Live Activity: the Lock Screen card, the Dynamic Island in its three sizes,
/// and the Watch's Smart Stack card. No buttons: a tap anywhere opens the app on its workout.
struct WorkoutActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            FamilyCard(state: context.state.drawn(isStale: context.isStale))
                .activityBackgroundTint(Ink.background)
                .activitySystemActionForegroundColor(Ink.primary)
        } dynamicIsland: { context in
            let state = context.state.drawn(isStale: context.isStale)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(state.caption.components(separatedBy: " · ").first ?? "")
                        .font(.footnote)
                        .fontDesign(.monospaced)
                        .foregroundStyle(Ink.secondary)
                        .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    WorkoutTime(state: state)
                        .font(.footnote)
                        .fontDesign(.monospaced)
                        .padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        ActivityLine(state: state)
                        ActivityBars(bars: state.bars, isPaused: state.isPaused)
                        ActivityCountRow(state: state)
                    }
                    .padding(.horizontal, 6)
                }
            } compactLeading: {
                PlaceText(state: state)
            } compactTrailing: {
                CompactFigure(state: state)
            } minimal: {
                if let count = state.count, count.runs || state.isPaused {
                    CountText(count: count)
                        .font(.caption.weight(.semibold))
                        .fontDesign(.monospaced)
                        .foregroundStyle(countColor(state))
                } else {
                    PlaceText(state: state)
                        .font(.caption.weight(.semibold))
                }
            }
            .keylineTint(state.tint)
        }
        .supplementalActivityFamilies([.small])
    }
}

/// The Lock Screen card, or, on the Watch, its small cut.
private struct FamilyCard: View {
    let state: WorkoutActivityState
    @Environment(\.activityFamily) private var family

    var body: some View {
        switch family {
        case .small: SmallCard(state: state)
        default: LockScreenCard(state: state)
        }
    }
}

/// "2/3": the set to do, or the next while resting.
private struct PlaceText: View {
    let state: WorkoutActivityState

    var body: some View {
        Text(state.place)
            .fontWeight(.semibold)
            .fontDesign(.monospaced)
            .foregroundStyle(state.isResting || state.isPaused ? Ink.primary : Ink.accent)
    }
}

/// The compact island's trailing side: the rest's count, a timed set's count, else the reps.
private struct CompactFigure: View {
    let state: WorkoutActivityState

    var body: some View {
        if let count = state.count {
            CountText(count: count)
                .fontWeight(.semibold)
                .fontDesign(.monospaced)
                .foregroundStyle(countColor(state))
        } else if state.isFinishing {
            Text("done").foregroundStyle(Ink.secondary)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(state.shortFigure)
                    .fontWeight(.semibold)
                    .fontDesign(.monospaced)
                Text(state.shortUnit)
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)
            }
            .foregroundStyle(Ink.primary)
        }
    }
}

/// A rest's count purple, a timed set's green while it runs, gray while it holds.
private func countColor(_ state: WorkoutActivityState) -> Color {
    guard let count = state.count, count.runs, !state.isPaused else { return Ink.secondary }
    return count.kind == .rest ? Ink.done : Ink.accent
}
