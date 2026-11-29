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
                    PlusPlusMark()
                        .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    WorkoutTime(state: state, isShort: true)
                        .font(.footnote)
                        .fontDesign(.monospaced)
                        .padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    LockScreenCard(state: state, inIsland: true)
                }
            } compactLeading: {
                PlusPlusMark()
            } compactTrailing: {
                CompactFigure(state: state)
            } minimal: {
                if let count = state.count, count.runs || state.isPaused {
                    CountText(count: count)
                        .font(.caption.weight(.semibold))
                        .fontDesign(.monospaced)
                        .foregroundStyle(countColor(state))
                } else {
                    PlusPlusMark()
                        .font(.caption)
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

/// The app's mark, "++": green SF Mono bold, as the finish's "++" is drawn.
struct PlusPlusMark: View {
    var body: some View {
        Text(verbatim: "++")
            .fontWeight(.bold)
            .fontDesign(.monospaced)
            .foregroundStyle(Ink.accent)
            .accessibilityLabel(Text(verbatim: "PlusPlus"))
    }
}

/// The compact island's trailing side: the rest's count, a timed set's count, else the reps,
/// with the weight after them where both fit.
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
            let figures = state.splitFigures
            ViewThatFits(in: .horizontal) {
                row(figures)
                if figures.count == 2 {
                    short(figures[0], at: figures[1])
                    short(figures[0], at: figures[1], showsUnit: false)
                }
                row(Array(figures.prefix(1)))
            }
        }
    }

    /// "5 @ 45 lb": the reps at the weight, where both with their words don't fit; without
    /// the weight's unit, "10 @ 100", where that doesn't either.
    private func short(
        _ reps: WorkoutActivityState.SplitFigure,
        at weight: WorkoutActivityState.SplitFigure,
        showsUnit: Bool = true,
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(reps.number)
                .fontWeight(.semibold)
                .fontDesign(.monospaced)
                .foregroundStyle(Ink.primary)
            Text(verbatim: "@")
                .font(.footnote)
                .foregroundStyle(Ink.secondary)
            Text(weight.number)
                .fontWeight(.semibold)
                .fontDesign(.monospaced)
                .foregroundStyle(Ink.primary)
            if showsUnit {
                Text(weight.unit)
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)
            }
        }
        .lineLimit(1)
        .fixedSize()
        .accessibilityLabel(
            Text(verbatim: "\(reps.number) \(reps.unit), \(weight.number) \(weight.unit)"),
        )
    }

    private func row(_ figures: [WorkoutActivityState.SplitFigure]) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            ForEach(figures, id: \.self) { figure in
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(figure.number)
                        .fontWeight(.semibold)
                        .fontDesign(.monospaced)
                        .foregroundStyle(Ink.primary)
                    Text(figure.unit)
                        .font(.footnote)
                        .foregroundStyle(Ink.secondary)
                }
                .lineLimit(1)
                .fixedSize()
            }
        }
    }
}

extension WorkoutActivityState {
    struct SplitFigure: Hashable {
        let number: String
        let unit: String
    }

    /// The set's numbers apart from their units, read back from the one string the app sends,
    /// "5 reps · 45 lb": a try build's shortcut, until the state carries them apart.
    var splitFigures: [SplitFigure] {
        figures.components(separatedBy: " · ").filter { !$0.isEmpty }.map { part in
            let pieces = part.split(separator: " ", maxSplits: 1)
            return SplitFigure(
                number: String(pieces.first ?? ""),
                unit: pieces.count > 1 ? String(pieces[1]) : "",
            )
        }
    }
}

/// A count is white, as on the workout screen, running or held: green is the set that's up
/// and purple is what's done, and a count is neither.
private func countColor(_: WorkoutActivityState) -> Color {
    Ink.primary
}

extension WorkoutActivityState {
    /// A state for the previews: Backward arm circles, one timed set, paused or running.
    static func preview(isPaused: Bool, sets: Int = 1, isResting: Bool = false) -> Self {
        Self(
            line: "Backward arm circles",
            figures: isResting ? "5 reps · 45 lb" : "1:00 min",
            shortFigure: "1:00",
            shortUnit: "",
            bars: (0 ..< sets).map { [$0 == 0 ? (isResting ? .toDo : .current) : .toDo] },
            caption: "Set 1 of \(sets)",
            place: "1/\(sets)",
            timeStart: .now.addingTimeInterval(-39),
            heldTime: 39,
            count: Count(
                kind: isResting ? .rest : .timedSet,
                start: .now,
                end: .now.addingTimeInterval(75),
                held: isPaused ? 75 : nil,
            ),
            startInEnd: nil,
            heldStartIn: nil,
            isPaused: isPaused,
            isResting: isResting,
            isFinishing: false,
            next: isResting ? "" : "Forward arm circles",
        )
    }
}

#Preview(
    "Long-pressed island",
    as: .dynamicIsland(.expanded),
    using: WorkoutActivityAttributes(workoutSessionID: UUID()),
) {
    WorkoutActivityWidget()
} contentStates: {
    WorkoutActivityState.preview(isPaused: true)
    WorkoutActivityState.preview(isPaused: false, sets: 3)
    WorkoutActivityState.preview(isPaused: false, sets: 3, isResting: true)
}
