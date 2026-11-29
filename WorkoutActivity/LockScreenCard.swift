import SwiftUI
import WidgetKit

/// The workout on the Lock Screen, and in the expanded island around the camera: one line
/// saying what to do next (the exercise and its numbers, or "Finish workout"), the set bars,
/// the caption line with the workout's time, and, only while a count runs or holds, the count
/// large. Resting, the line already names the next set, so a rest run out to 0:00 with the app
/// asleep still reads right. Paused, everything is gray and "Paused" stands where the time
/// was.
struct LockScreenCard: View {
    let state: WorkoutActivityState

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ActivityLine(state: state)
            ActivityBars(bars: state.bars, isPaused: state.isPaused)
            HStack(alignment: .firstTextBaseline) {
                Text(state.caption)
                    .foregroundStyle(Ink.secondary)
                Spacer(minLength: 8)
                WorkoutTime(state: state)
            }
            .font(.footnote)
            .fontDesign(.monospaced)
            ActivityCountRow(state: state)
        }
        .padding(14)
    }
}

/// What to do next: the name, then what the set asks for at the line's end, or on a line of
/// its own under the name when the two don't fit side by side.
struct ActivityLine: View {
    let state: WorkoutActivityState

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                name
                Spacer(minLength: 8)
                figures
            }
            VStack(alignment: .leading, spacing: 2) {
                name
                figures
            }
        }
    }

    private var name: some View {
        Text(state.line)
            .font(.body.weight(.semibold))
            .foregroundStyle(state.isPaused ? Ink.secondary : Ink.primary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var figures: some View {
        Text(state.figures)
            .font(.subheadline.weight(.semibold))
            .fontDesign(.monospaced)
            .foregroundStyle(state.isPaused ? Ink.secondary : Ink.primary)
            .lineLimit(1)
            .fixedSize()
    }
}

/// The count, large, with "rest" after a rest's and "Start in 0:04" at the far end before a
/// timed set begins; nothing when no count runs or holds.
struct ActivityCountRow: View {
    let state: WorkoutActivityState
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 42

    var body: some View {
        if let count = state.count {
            HStack(alignment: .lastTextBaseline, spacing: 8) {
                CountText(count: count)
                    .font(.system(size: size, weight: .bold, design: .monospaced))
                    .foregroundStyle(state.isPaused ? Ink.secondary : Ink.primary)
                if count.kind == .rest {
                    Text("rest")
                        .font(.subheadline)
                        .foregroundStyle(Ink.secondary)
                }
                Spacer(minLength: 0)
                StartInText(state: state)
                    .font(.footnote)
                    .fontDesign(.monospaced)
            }
        }
    }
}

/// The Watch's Smart Stack card, the Lock Screen card cut to its small size: the name, the
/// bars, then the one large thing, the set's numbers, or the count with "rest" and the next
/// set's place beside it.
struct SmallCard: View {
    let state: WorkoutActivityState

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(state.line)
                .font(.headline)
                .lineLimit(1)
                .foregroundStyle(state.isPaused ? Ink.secondary : Ink.primary)
            ActivityBars(bars: state.bars, isPaused: state.isPaused, height: 3)
            if let count = state.count {
                HStack(alignment: .lastTextBaseline, spacing: 4) {
                    CountText(count: count)
                        .font(.system(.title, design: .monospaced, weight: .bold))
                    if count.kind == .rest {
                        Text("rest").font(.footnote).foregroundStyle(Ink.secondary)
                    }
                    Spacer(minLength: 0)
                    Text(state.caption.components(separatedBy: " · ").first ?? "")
                        .font(.caption2)
                        .fontDesign(.monospaced)
                        .foregroundStyle(Ink.secondary)
                        .lineLimit(1)
                }
            } else {
                Text(state.figures.isEmpty ? state.caption : state.figures)
                    .font(.system(.title3, design: .monospaced, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        }
        .foregroundStyle(Ink.primary)
        .padding(.horizontal, 4)
    }
}
