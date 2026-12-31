import ActivityKit
import ColorTokens
import LiveActivity
import SwiftUI
import WidgetKit

/// The workout's Live Activity: the Lock Screen card, the Dynamic Island in its three sizes,
/// and the Watch's Smart Stack card. No buttons: a tap anywhere opens the app on its workout.
///
/// Where the island is limited in width (the phone in landscape, or beside other activities),
/// each side has a 28 pt circle: "++" on the left, the reps' number alone on the right, and
/// nothing there for a count, which can't fit, so the system hides that side.
struct WorkoutActivityWidget: Widget {
    /// The long-pressed island's text grows no larger: it is at most 160 pt tall, and past
    /// this size its large row is cut off at the bottom.
    private static let largestIslandText = DynamicTypeSize.xxxLarge

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            FamilyCard(state: context.state.drawn(isStale: context.isStale))
        } dynamicIsland: { context in
            let state = context.state.drawn(isStale: context.isStale)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    IslandLeading(state: state)
                        .padding(.leading, 6)
                        .dynamicTypeSize(...Self.largestIslandText)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    IslandTrailing(state: state)
                        .padding(.trailing, 6)
                        .dynamicTypeSize(...Self.largestIslandText)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    LockScreenCard(state: state, inIsland: true)
                        .dynamicTypeSize(...Self.largestIslandText)
                }
            } compactLeading: {
                CompactLeading(state: state)
            } compactTrailing: {
                CompactFigure(state: state)
            } minimal: {
                MinimalFigure(state: state)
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
        case .small:
            SmallCard(state: state)
                .activityBackgroundTint(.black)
                .activitySystemActionForegroundColor(.white)
        default:
            LockScreenCard(state: state)
                .activityBackgroundTint(Color.pp(.background))
                .activitySystemActionForegroundColor(Color.pp(.textPrimary))
        }
    }
}

/// The app's mark, "++": green SF Mono bold, as the finish's "++" is drawn.
struct PlusPlusMark: View {
    var body: some View {
        Text(verbatim: "++")
            .fontWeight(.bold)
            .fontDesign(.monospaced)
            .foregroundStyle(Color.pp(.accent))
            .accessibilityLabel(Text(verbatim: "PlusPlus"))
    }
}

/// The long-pressed island left of the camera: "++", then a fresh heart rate at the size of the
/// workout's time across from it. Where the two don't fit there, as they may not at the largest
/// text sizes, "++" alone.
private struct IslandLeading: View {
    let state: WorkoutActivityState

    var body: some View {
        if let beats = state.heartRate {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    PlusPlusMark()
                    HeartRateText(beats: beats)
                        .font(.footnote)
                }
                PlusPlusMark()
            }
        } else {
            PlusPlusMark()
        }
    }
}

/// The long-pressed island right of the camera: the workout's time, on the baseline of "++" and
/// the heart rate across from it, whose larger "++" sets it lower.
private struct IslandTrailing: View {
    let state: WorkoutActivityState

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            PlusPlusMark()
                .fixedSize()
                .frame(width: 0)
                .hidden()
            WorkoutTime(state: state, isShort: true)
                .font(.footnote)
                .fontDesign(.monospaced)
        }
    }
}

/// The compact island's leading side: a fresh heart rate in place of "++", at the size of the
/// reps across from it. Three digits widen the island about 10 pt on that side, and the clock
/// and the battery stay. "++" with none, and limited in width,
/// where a heart and a number don't fit a 28 pt circle.
private struct CompactLeading: View {
    let state: WorkoutActivityState
    @Environment(\.isDynamicIslandLimitedInWidth) private var isLimited

    var body: some View {
        if let beats = state.heartRate, !isLimited {
            HeartRateText(beats: beats)
        } else {
            PlusPlusMark()
        }
    }
}

/// The compact island's trailing side: the rest's count, a timed set's count, else the reps.
/// Limited in width, the reps' number alone, and nothing in place of a count or "done".
private struct CompactFigure: View {
    let state: WorkoutActivityState
    @Environment(\.isDynamicIslandLimitedInWidth) private var isLimited

    var body: some View {
        if let count = state.count {
            if !isLimited {
                CountText(count: count)
                    .fontWeight(.semibold)
                    .fontDesign(.monospaced)
                    .foregroundStyle(Color.pp(.textPrimary))
            }
        } else if state.isFinishing {
            if !isLimited {
                Text("done").foregroundStyle(Color.pp(.textSecondary))
            }
        } else if let reps = state.figures.first {
            // The reps alone: each side of the camera has about 52 pt before the island
            // pushes the clock and the battery off, and the weight with them takes more.
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(reps.number)
                    .fontWeight(.semibold)
                    .fontDesign(.monospaced)
                    .foregroundStyle(Color.pp(.textPrimary))
                if !isLimited {
                    Text(reps.unit)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Color.pp(.textSecondary))
                }
            }
            .lineLimit(1)
            .fixedSize()
        }
    }
}

/// The island beside another app's activity: the count while one runs or holds, else "++".
/// Whether it joins the camera or stands apart, the system gives it at most 31 pt of its 45, so
/// the count takes the first form that fits whole: in SF Mono, as the app's numbers are; from
/// ten minutes, "22:16", in narrow figures; and past an hour, or limited in width to a 28 pt
/// circle, a ring. The sizes are fixed, as the island draws text at one size whatever the
/// phone's: a caption there is 13 pt, at which even "0:00" was cut to "0:…".
private struct MinimalFigure: View {
    let state: WorkoutActivityState

    var body: some View {
        if let count = state.count, count.runs || state.isPaused {
            ViewThatFits(in: .horizontal) {
                CountText(count: count)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                CountText(count: count)
                    .font(.system(size: 13, weight: .semibold).width(.condensed))
                CountRing(count: count)
            }
            .foregroundStyle(Color.pp(.textPrimary))
        } else {
            PlusPlusMark()
                .font(.caption)
        }
    }
}

/// A count as a ring, where its time doesn't fit: filling from its start to its end by itself
/// with the app asleep, or held, as paused, at the share it had. A rest's fills with purple, as
/// `RestBar` does, and a timed set's with the green of the bar for the set that is up. It reads
/// out as its time.
private struct CountRing: View {
    let count: WorkoutActivityState.Count

    var body: some View {
        Group {
            if count.held != nil {
                ProgressView(value: count.heldShare)
            } else {
                ProgressView(timerInterval: count.start ... count.end, countsDown: false) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
            }
        }
        .progressViewStyle(.circular)
        .tint(count.kind == .rest ? Color.pp(.done) : Color.pp(.accent))
        .frame(width: 22, height: 22)
        .accessibilityRepresentation { CountText(count: count) }
    }
}
