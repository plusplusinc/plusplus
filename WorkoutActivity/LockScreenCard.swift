import SwiftUI
import WidgetKit

/// The workout on the Lock Screen, laid out as the workout screen's current exercise is: the
/// exercise's name with the workout's time at the line's end, the set bars, the caption line
/// saying where the set stands, with a fresh heart rate at its end, then what matters now, large,
/// always in the same place and at one size: the set's numbers, each with its unit beside it, or
/// a count, a rest's with "rest" beside it; and at that row's end, small, what's next, "next rest
/// 2:30". Resting, the name is already the next set's and what's next says what it asks for, so a
/// rest run out to 0:00 with the app asleep still reads right. Resting before another exercise,
/// the title is "Rest", one bar fills over the rest in place of the set bars, and what's next
/// names the exercise with its numbers under it. Paused, only the workout's time changes.
/// After the last set there is nothing large, and the card is only as tall as what it says.
struct LockScreenCard: View {
    let state: WorkoutActivityState
    /// In the long-pressed island: no "++" and no workout's time, which stand beside the
    /// camera there.
    var inIsland = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 36
    @ScaledMetric(relativeTo: .body) private var markLift: CGFloat = 0.66

    /// The largest text at which a rest before another exercise, the tallest card, has room for
    /// a line more in the 160 pt the system gives a Lock Screen card.
    private static let largestRestText = DynamicTypeSize.large

    /// The large row's size in the island, which has less height than the card.
    @ScaledMetric(relativeTo: .largeTitle) private var islandSize: CGFloat = 30
    /// The least width a name under "next" keeps, short of room, before what's next is left out:
    /// about eight characters a line.
    @ScaledMetric(relativeTo: .footnote) private var nameRoom: CGFloat = 64

    var body: some View {
        VStack(alignment: .leading, spacing: inIsland ? 6 : 8) {
            if inIsland {
                // The island has no line for the caption, and the large row's numbers can fill
                // it, so the caption stands whole at the name's end, and the name is cut short
                // with "…" where the two don't fit, as at the largest text sizes: held whole it
                // would widen the island's content past its edges, which cut it on both sides,
                // and a second line would push the large row past the island's bottom.
                HStack(alignment: .firstTextBaseline) {
                    name
                    Spacer(minLength: 8)
                    islandCaption.layoutPriority(1)
                }
            } else {
                HStack(alignment: .firstTextBaseline) {
                    // Level with the middle of the name's capitals, as the rail's dot is: at
                    // one size a "+" of SF Mono sits that much under it.
                    PlusPlusMark()
                        .font(.body)
                        .baselineOffset(markLift)
                    name
                    Spacer(minLength: 8)
                    WorkoutTime(state: state)
                        .font(.footnote)
                        .fontDesign(.monospaced)
                }
            }
            if state.isRestBeforeExercise, let count = state.count {
                RestBar(count: count)
            } else {
                ActivityBars(bars: state.bars)
            }
            if !inIsland {
                captionLine
            }
            if !state.isFinishing {
                largeRow(size: inIsland ? islandSize : size)
            }
        }
        .padding(.horizontal, inIsland ? 6 : 14)
        .padding(.vertical, inIsland ? 0 : 14)
        // With no large row under them, the island's bars would run into its rounded bottom.
        .padding(.bottom, inIsland && state.isFinishing ? 12 : 0)
    }

    private var name: some View {
        Text(state.title)
            .font(.body.weight(.semibold))
            .foregroundStyle(Ink.primary)
            .lineLimit(1)
    }

    /// Where the set stands, and a fresh heart rate at the line's end, left out where the two
    /// don't fit, as at the largest text sizes. An exercise of one set has no place to say, nor
    /// a rest before another exercise: the heart rate alone, its line kept, empty, once the
    /// workout has had one, so the card's height stays as the number comes and goes; or no line at
    /// all. That rest's three lines of what's next leave the line no height past
    /// `largestRestText`, so there it never shows.
    @ViewBuilder
    private var captionLine: some View {
        let hasRoom = !state.isRestBeforeExercise || textSize <= Self.largestRestText
        if let beats = state.heartRate, hasRoom {
            heartRateLine(beats)
        } else if hasCaption {
            cardCaption
        } else if state.hadHeartRate, hasRoom, !state.isFinishing {
            heartRateLine(0).hidden()
        }
    }

    private var hasCaption: Bool {
        !state.caption.characters.isEmpty
    }

    private func heartRateLine(_ beats: Int) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                cardCaption
                Spacer(minLength: hasCaption ? 8 : 0)
                HeartRateText(beats: beats)
                    .font(.footnote)
            }
            cardCaption
        }
    }

    private var cardCaption: some View {
        Text(state.caption)
            .smallText()
            .lineLimit(1)
    }

    private var islandCaption: some View {
        Text(state.caption)
            .smallText()
            .lineLimit(1)
            .fixedSize()
    }

    /// The large numbers, or the count, with what's next at the row's end on their baseline.
    /// "next" is always its first line. Short of room, a unit with a side stacks, "lb" over
    /// "/side"; then a name too long for the room left wraps to two lines
    /// and is cut with "…"; and where even its least room is too wide, at the largest text
    /// sizes, what's next is left out whole. The numbers keep their one size and are never cut.
    private func largeRow(size: CGFloat) -> some View {
        ViewThatFits(in: .horizontal) {
            largeRow(size: size, stacksUnits: false)
            largeRow(size: size, stacksUnits: false, joins: true)
            largeRow(size: size, stacksUnits: true)
            largeRow(size: size, stacksUnits: true, joins: true)
            largeRow(size: size, stacksUnits: true, nameRoom: nameRoom)
            largeRow(size: size, stacksUnits: true, showsNext: false)
        }
    }

    private func largeRow(
        size: CGFloat,
        stacksUnits: Bool,
        joins: Bool = false,
        nameRoom: CGFloat? = nil,
        showsNext: Bool = true,
    ) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: 0) {
            large(size: size, stacksUnits: stacksUnits)
                .rolls(on: largeKey, reduceMotion: reduceMotion)
                .layoutPriority(1)
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 2) {
                StartInText(state: state)
                // Not beside "Start in", where it would read as what starts in that time.
                if showsNext, state.startInEnd == nil, let next = state.next {
                    NextText(next: next, joins: joins, nameRoom: nameRoom)
                }
            }
            .smallText()
            .rolls(on: nextKey, reduceMotion: reduceMotion)
            // Ahead of the spacer, so a name cut to fit takes all the room the numbers leave.
            .layoutPriority(0.5)
        }
    }

    /// What the large side shows, as its roll knows it: a count by its kind, so +15 s, a pause,
    /// and its own running change it in place, else the set's numbers.
    private var largeKey: String {
        state.count.map { "\($0.kind)" } ?? state.figures.map { $0.number + $0.unit }.joined()
    }

    /// What the row's end shows: "Start in", or what's next by its words.
    private var nextKey: String {
        guard state.startInEnd == nil else { return "Start in" }
        return [state.next?.text, state.next?.detail].compactMap(\.self).joined(separator: "\n")
    }

    /// The count while one runs or holds, else the set's numbers, each unit beside its number,
    /// or, where `stacksUnits`, a unit with a side in two lines, its last on the baseline.
    private func large(size: CGFloat, stacksUnits: Bool) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: 14) {
            if let count = state.count {
                HStack(alignment: .lastTextBaseline, spacing: 6) {
                    CountText(count: count)
                        .font(.system(size: size, weight: .bold, design: .monospaced))
                        .foregroundStyle(Ink.primary)
                        .fixedSize()
                    // Before another exercise the title says "Rest".
                    if count.kind == .rest, !state.isRestBeforeExercise {
                        unit(["rest"])
                    }
                }
            } else {
                ForEach(state.figures, id: \.self) { figure in
                    HStack(alignment: .lastTextBaseline, spacing: 6) {
                        Text(figure.number)
                            .font(.system(size: size, weight: .bold, design: .monospaced))
                            .foregroundStyle(Ink.primary)
                            .lineLimit(1)
                            .fixedSize()
                        if !figure.unit.isEmpty {
                            unit(stacksUnits ? Self.unitLines(figure.unit) : [figure.unit])
                        }
                    }
                }
            }
        }
    }

    private func unit(_ lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(lines, id: \.self) { line in
                Text(line)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(Ink.secondary)
    }

    /// A unit in short lines, what it counts, then the side it is for, "lb" "/side", "reps"
    /// "per side"; else whole: `PlanFigure.unitLines`, which this extension can't reach.
    static func unitLines(_ unit: String) -> [String] {
        for side in ["/side", " per side"] where unit.hasSuffix(side) && unit != side {
            return [String(unit.dropLast(side.count)), side.trimmingCharacters(in: .whitespaces)]
        }
        return [unit]
    }
}

/// The Watch's Smart Stack card, the Lock Screen card cut to its small size: the name, the
/// bars, then the one large thing, the set's numbers, or the count with "rest" and the next
/// set's place beside it. Resting before another exercise: "Rest", the rest's filling bar, the
/// count, and the exercise's name where the place stands.
struct SmallCard: View {
    let state: WorkoutActivityState

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(state.title)
                .font(.headline)
                .lineLimit(1)
                .foregroundStyle(Ink.primary)
            if state.isRestBeforeExercise, let count = state.count {
                RestBar(count: count, height: 3)
            } else {
                ActivityBars(bars: state.bars, height: 3)
            }
            if let count = state.count {
                HStack(alignment: .lastTextBaseline, spacing: 4) {
                    CountText(count: count)
                        .font(.system(.title, design: .monospaced, weight: .bold))
                    if count.kind == .rest, !state.isRestBeforeExercise {
                        Text("rest")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(Ink.secondary)
                    }
                    Spacer(minLength: 0)
                    if let beside = state.isRestBeforeExercise ? state.next?.text : state
                        .placeText
                    {
                        Text(beside)
                            .font(.caption2.weight(.medium))
                            .fontDesign(.monospaced)
                            .foregroundStyle(Ink.secondary)
                            .lineLimit(1)
                    }
                }
            } else if state.figures.isEmpty {
                // White, as the Watch's other large text is; nothing after an exercise of one
                // set, which has no place to say.
                let caption = String(state.caption.characters)
                if !caption.isEmpty {
                    Text(caption)
                        .font(.system(.title3, design: .monospaced, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
            } else {
                // Each number with its unit beside it, as on the Lock Screen card.
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    ForEach(state.figures, id: \.self) { figure in
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text(figure.number)
                                .font(.system(.title2, design: .monospaced, weight: .bold))
                            Text(figure.unit)
                                .font(.footnote.weight(.medium))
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
