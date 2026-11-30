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
    /// In the long-pressed island: no "++" and no workout's time, which stand beside the
    /// camera there.
    var inIsland = false
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 36
    @ScaledMetric(relativeTo: .body) private var markLift: CGFloat = 0.66

    /// The large row's size in the island, which has less height than the card.
    @ScaledMetric(relativeTo: .largeTitle) private var islandSize: CGFloat = 30

    var body: some View {
        VStack(alignment: .leading, spacing: inIsland ? 6 : 8) {
            HStack(alignment: .firstTextBaseline) {
                // Level with the middle of the name's capitals, as the rail's dot is: at one
                // size a "+" of SF Mono sits that much under it.
                if !inIsland {
                    PlusPlusMark()
                        .font(.body)
                        .baselineOffset(markLift)
                }
                Text(state.line)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Ink.primary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                if inIsland {
                    // The island has no line for the caption, and the large row's numbers can
                    // fill it, so the caption stands whole at the name's end.
                    Text(caption)
                        .font(.footnote)
                        .fontDesign(.monospaced)
                        .foregroundStyle(Ink.secondary)
                        .lineLimit(1)
                        .fixedSize()
                        .layoutPriority(1)
                } else {
                    WorkoutTime(state: state)
                        .font(.footnote)
                        .fontDesign(.monospaced)
                }
            }
            ActivityBars(bars: state.bars, isPaused: state.isPaused)
            let caption = caption
            // Resting, what the set named asks for, since the count has its numbers' place.
            // A time written "1:00" needs no "min" after it.
            let coming = state.splitFigures
                .map { $0.number.contains(":") ? $0.number : "\($0.number) \($0.unit)" }
                .joined(separator: " · ")
            let then = state.isResting ? coming : ""
            if inIsland {
                // The island is short: what follows stands at the large row's end, not on a
                // line of its own.
                HStack(alignment: .lastTextBaseline) {
                    large(size: islandSize)
                    Spacer(minLength: 8)
                    VStack(alignment: .trailing, spacing: 2) {
                        if !then.isEmpty {
                            Text("then \(then)")
                        }
                        StartInText(state: state)
                    }
                    .lineLimit(1)
                    .font(.footnote)
                    .fontDesign(.monospaced)
                    .foregroundStyle(Ink.secondary)
                }
            } else {
                // No line at all for an exercise of one set with nothing else to say.
                if !caption.characters.isEmpty || !then.isEmpty {
                    HStack(alignment: .firstTextBaseline) {
                        Text(caption)
                            .layoutPriority(1)
                        Spacer(minLength: 8)
                        if !then.isEmpty {
                            Text("then \(then)")
                                .lineLimit(1)
                        }
                    }
                    .font(.footnote)
                    .fontDesign(.monospaced)
                    .foregroundStyle(Ink.secondary)
                }
                HStack(alignment: .firstTextBaseline) {
                    large(size: size)
                    Spacer(minLength: 0)
                    StartInText(state: state)
                        .font(.footnote)
                        .fontDesign(.monospaced)
                }
            }
        }
        .padding(.horizontal, inIsland ? 6 : 14)
        .padding(.vertical, inIsland ? 0 : 14)
    }

    /// The count while one runs or holds, else the set's numbers; after the last set, their
    /// room, empty.
    private func large(size: CGFloat) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            if let count = state.count {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    CountText(count: count)
                        .font(.system(size: size, weight: .bold, design: .monospaced))
                        .foregroundStyle(Ink.primary)
                    if count.kind == .rest {
                        unit("rest")
                    }
                }
            } else {
                ForEach(figures, id: \.self) { figure in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        number(figure.number, size: size)
                        unit(figure.unit)
                    }
                }
                // Holds the row's height after the last set, when there are no numbers.
                number(" ", size: size).accessibilityHidden(true)
            }
        }
    }

    private func number(_ text: String, size: CGFloat) -> some View {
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

    /// The caption, gray, but for the set's number and its side, in the color of the bar they
    /// name, as on the workout screen and the Watch: green while that set is up, purple once
    /// done; gray while resting, when the set named is still to do. Read back from the one
    /// string the app sends, "Set 2 of 3 · Left": a try build's shortcut.
    private var caption: AttributedString {
        let color: Color? = state.isFinishing ? Ink.done : state.isResting ? nil : Ink.accent
        var whole = AttributedString()
        var parts = state.caption.components(separatedBy: " · ")
        // "Set 1 of 1" says nothing: an exercise of one set shows only its side or what
        // follows in its round.
        let oneSet = state.bars.count == 1
        if oneSet {
            parts.removeFirst()
        }
        for (index, part) in parts.enumerated() {
            if index > 0 {
                whole += AttributedString(" · ")
            }
            if index == 0, !oneSet {
                let words = part.split(separator: " ")
                for (at, word) in words.enumerated() {
                    var run = AttributedString((at > 0 ? " " : "") + word)
                    if at == 1 {
                        run.foregroundColor = color
                    }
                    whole += run
                }
            } else {
                var run = AttributedString(part)
                if !part.hasPrefix("then") {
                    run.foregroundColor = color
                }
                whole += run
            }
        }
        return whole
    }

    private var figures: [WorkoutActivityState.SplitFigure] {
        state.splitFigures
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
                .foregroundStyle(Ink.primary)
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
            } else if state.figures.isEmpty {
                Text(state.caption)
                    .font(.system(.title3, design: .monospaced, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            } else {
                // Each number with its unit beside it, as on the Lock Screen card.
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    ForEach(state.splitFigures, id: \.self) { figure in
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text(figure.number)
                                .font(.system(.title2, design: .monospaced, weight: .bold))
                            Text(figure.unit)
                                .font(.footnote)
                                .foregroundStyle(Ink.secondary)
                        }
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            }
        }
        .foregroundStyle(Ink.primary)
        .padding(.horizontal, 4)
        // The Watch's card is dark whatever the phone's appearance, as the Watch app is.
        .environment(\.colorScheme, .dark)
    }
}
