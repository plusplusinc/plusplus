import SwiftUI
import WidgetKit

/// The workout on the Lock Screen, laid out as the workout screen's current exercise is: the
/// exercise's name with the workout's time at the line's end, the set bars, the caption line,
/// then what matters now, large, always in the same place and at one size: the set's numbers,
/// each with its unit beside it, or a count, a rest's with "rest" beside it. Resting, the name
/// is already the next set's and the caption line's end says what it asks for, so a rest run
/// out to 0:00 with the app asleep still reads right. Paused, only the workout's time changes.
/// After the last set there is nothing large, and the card is only as tall as what it says.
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
            if inIsland {
                // The island has no line for the caption, and the large row's numbers can fill
                // it, so the caption stands whole at the name's end; under the name where the
                // two don't fit side by side, as at the largest text sizes.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline) {
                        name.fixedSize()
                        Spacer(minLength: 8)
                        islandCaption
                    }
                    // Each line cut short with "…" where even alone it is too wide, as at the
                    // largest text sizes: a line held at its whole width would widen the island's
                    // content past its edges, which cut it on both sides.
                    VStack(alignment: .leading, spacing: 2) {
                        name
                        Text(state.caption)
                            .smallText()
                            .lineLimit(1)
                    }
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
            ActivityBars(bars: state.bars)
            let caption = state.caption
            if inIsland {
                // The island is short: what follows stands at the large row's end, not on a
                // line of its own.
                if !state.isFinishing {
                    HStack(alignment: .lastTextBaseline) {
                        large(size: islandSize)
                        Spacer(minLength: 8)
                        VStack(alignment: .trailing, spacing: 2) {
                            then
                            StartInText(state: state)
                        }
                        .lineLimit(1)
                        // Smaller rather than cut off where the large row leaves too little
                        // room, as at the larger text sizes.
                        .minimumScaleFactor(0.6)
                        .smallText()
                    }
                }
            } else {
                // No line at all for an exercise of one set with nothing else to say.
                // What follows stands at the caption's end, or under it where the two don't fit
                // side by side, as at the largest text sizes.
                if !caption.characters.isEmpty || state.isResting {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(caption)
                            Spacer(minLength: 8)
                            then
                        }
                        .lineLimit(1)
                        .fixedSize(horizontal: false, vertical: true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(caption)
                            then
                        }
                    }
                    .smallText()
                }
                if !state.isFinishing {
                    HStack(alignment: .firstTextBaseline) {
                        large(size: size)
                        Spacer(minLength: 0)
                        StartInText(state: state)
                            .smallText()
                    }
                }
            }
        }
        .padding(.horizontal, inIsland ? 6 : 14)
        .padding(.vertical, inIsland ? 0 : 14)
        // With no large row under them, the island's bars would run into its rounded bottom.
        .padding(.bottom, inIsland && state.isFinishing ? 12 : 0)
    }

    private var name: some View {
        Text(state.line)
            .font(.body.weight(.semibold))
            .foregroundStyle(Ink.primary)
            .lineLimit(1)
    }

    /// Resting, what the set named asks for, "then 5 reps · 45 lb", since the count has its
    /// numbers' place.
    @ViewBuilder private var then: some View {
        if state.isResting {
            Text("then \(state.figuresText)")
        }
    }

    private var islandCaption: some View {
        Text(state.caption)
            .smallText()
            .lineLimit(1)
            .fixedSize()
    }

    /// The count while one runs or holds, else the set's numbers.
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
                ForEach(state.figures, id: \.self) { figure in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(figure.number)
                            .font(.system(size: size, weight: .bold, design: .monospaced))
                            .foregroundStyle(Ink.primary)
                            .lineLimit(1)
                            .fixedSize()
                        if !figure.unit.isEmpty {
                            unit(figure.unit)
                        }
                    }
                }
            }
        }
    }

    private func unit(_ text: String) -> some View {
        Text(text)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(Ink.secondary)
            .lineLimit(1)
            .fixedSize()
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
            ActivityBars(bars: state.bars, height: 3)
            if let count = state.count {
                HStack(alignment: .lastTextBaseline, spacing: 4) {
                    CountText(count: count)
                        .font(.system(.title, design: .monospaced, weight: .bold))
                    if count.kind == .rest {
                        Text("rest")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(Ink.secondary)
                    }
                    Spacer(minLength: 0)
                    if let place = state.placeText {
                        Text(place)
                            .font(.caption2.weight(.medium))
                            .fontDesign(.monospaced)
                            .foregroundStyle(Ink.secondary)
                            .lineLimit(1)
                    }
                }
            } else if state.figures.isEmpty {
                // White, as the Watch's other large text is.
                Text(String(state.caption.characters))
                    .font(.system(.title3, design: .monospaced, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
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
