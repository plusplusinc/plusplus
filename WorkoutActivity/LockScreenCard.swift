import SwiftUI
import WidgetKit

/// The workout on the Lock Screen, laid out as the workout screen's current exercise is: the
/// exercise's name with the workout's time at the line's end, the set bars, the caption line,
/// then what matters now, large, always in the same place and at one size: the set's numbers,
/// each with its unit beside it, or a count, a rest's with "rest" beside it. Resting, the name
/// is already the next set's and the caption line's end says what it asks for, so a rest run
/// out to 0:00 with the app asleep still reads right. Paused, only the workout's time changes.
struct LockScreenCard: View {
    let state: WorkoutActivityState
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 36

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(state.line)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Ink.primary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                WorkoutTime(state: state)
                    .font(.footnote)
                    .fontDesign(.monospaced)
            }
            ActivityBars(bars: state.bars, isPaused: state.isPaused)
            HStack(alignment: .firstTextBaseline) {
                Text(state.caption)
                Spacer(minLength: 8)
                if state.isResting, !state.figures.isEmpty {
                    Text("then \(state.figures)")
                        .lineLimit(1)
                }
            }
            .font(.footnote)
            .fontDesign(.monospaced)
            .foregroundStyle(Ink.secondary)
            large
        }
        .padding(14)
    }

    /// The count while one runs or holds, else the set's numbers; after the last set, their
    /// room, empty.
    @ViewBuilder private var large: some View {
        if let count = state.count {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                CountText(count: count)
                    .font(.system(size: size, weight: .bold, design: .monospaced))
                    .foregroundStyle(Ink.primary)
                if count.kind == .rest {
                    unit("rest")
                }
                Spacer(minLength: 0)
                StartInText(state: state)
                    .font(.footnote)
                    .fontDesign(.monospaced)
            }
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                ForEach(figures, id: \.self) { figure in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        number(figure.number)
                        unit(figure.unit)
                    }
                }
                // Holds the row's height after the last set, when there are no numbers.
                number(" ").accessibilityHidden(true)
            }
        }
    }

    private func number(_ text: String) -> some View {
        Text(text)
            .font(.system(size: size, weight: .bold, design: .monospaced))
            .foregroundStyle(Ink.primary)
            .lineLimit(1)
            .fixedSize()
    }

    private func unit(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(Ink.secondary)
            .lineLimit(1)
            .fixedSize()
    }

    private struct Figure: Hashable {
        let number: String
        let unit: String
    }

    /// The set's numbers apart from their units, read back from the one string the app sends,
    /// "5 reps · 45 lb": a try build's shortcut, until the state carries them apart.
    private var figures: [Figure] {
        state.figures.components(separatedBy: " · ").filter { !$0.isEmpty }.map { part in
            let pieces = part.split(separator: " ", maxSplits: 1)
            return Figure(
                number: String(pieces.first ?? ""),
                unit: pieces.count > 1 ? String(pieces[1]) : "",
            )
        }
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
