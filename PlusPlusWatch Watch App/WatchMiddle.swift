import DesignSystem
import SwiftUI
import WorkoutStore

/// The big middle: the set's numbers, each with what it counts on its line, "10 reps  135 lb",
/// at the figure's full size or shrunk together down to `besideFloor`, whichever is the largest
/// that fits across; a per-side word in two short lines beside its number, "lb" over "/side".
/// Where even the floor does not fit (a narrower watch, longer numbers, larger text), each
/// number goes over its word instead, as a count and its label do, at full size where it fits
/// and shrunk together to fit where it does not (`ShrunkToFit`), a number never cut short. A
/// count keeps its word over it, "Rest", while it shrinks two steps at most (the 42 mm's rests),
/// and shows alone where room is shorter (the 40 mm SE's rest before a set a side, its caption
/// on two lines). A count's digits roll by its seconds (`countLeft`), down as each goes and up on
/// +15, as the
/// phone's rest does.
struct WatchMiddle: View {
    let middle: WatchFace.Middle
    /// The set the figures are of.
    var set: PlannedSet?
    var isQuiet = false
    var countLeft: Double?
    /// The largest share of its full size a timed set's count is drawn at.
    var countScale: CGFloat = 1
    /// The figures in words, one for each (`WatchFace.spokenFigures`).
    var spokenFigures: [String] = []
    /// What each figure is to the crown (`WatchFace.turns`) and called, and the one that has it.
    var turns: [PlanPart] = []
    var turnNames: [String] = []
    var taken: PlanPart?
    var tapFigure: (PlanPart) -> Void = { _ in }
    var stepFigure: (PlanPart, Int) -> Void = { _, _ in }
    /// The set whose words went under its numbers, where they stay while it is up, so a number
    /// turned shorter, "10 reps" to "9", does not move from under the eye. The next set is fitted
    /// afresh.
    @State private var under: PlannedSet?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The smallest share of the figure's full size the numbers shrink to, to keep their words
    /// beside them; below it, the words go under.
    static let besideFloor: CGFloat = 0.7
    /// The sizes tried with the words beside, largest first, down to the floor.
    private static let besideSteps: [CGFloat] = [1, 0.95, 0.9, 0.85, 0.8, 0.75]
        .filter { $0 > besideFloor } + [besideFloor]
    /// The figures' ways to draw, in the order tried: words beside at each step, then under.
    private static let fits = besideSteps.map { Fit(words: .beside, scale: $0) }
        + shrinkSteps.map { Fit(words: .under, scale: $0) }

    /// A count's ways to draw, in the order tried: under its word while it shrinks two steps at
    /// most, then alone.
    private static let countFits = shrinkSteps.prefix(3).map { Fit(words: .over, scale: $0) }
        + shrinkSteps.map { Fit(words: .none, scale: $0) }

    /// A way to draw the middle: where its words go, and its figures' share of their full size.
    private struct Fit: Hashable {
        enum Words {
            case beside
            case under
            case over
            case none
        }

        let words: Words
        let scale: CGFloat
    }

    /// Between two figures side by side, words under them.
    private static let figureGap: CGFloat = 28
    /// Between one figure's word and the next figure's number, words beside: plainly wider than
    /// `besideGap`, so each word reads with its own number; it holds as the numbers shrink, as
    /// the words beside it do.
    private static let pairGap: CGFloat = 12
    /// Between a number and its word beside it.
    private static let besideGap: CGFloat = 4
    /// Between the digits, cut to their own height (`ppWatchDigits`), and the words over or
    /// under them.
    private static let wordGap: CGFloat = 5
    /// Between all logged's count and the words under it, whose line keeps its room over their
    /// letters: 6.5 between the ink, so the SE's two lines of words fit over Finish.
    private static let detailGap: CGFloat = 4
    /// Between a count's word over it, "Rest", and its digits, both cut to their own height:
    /// the least room between two lines' ink, 6, and 1.5 for a round digit's top and a round
    /// letter's foot, "S", which pass the cap height and the baseline.
    private static let labelGap: CGFloat = 7.5

    var body: some View {
        Group {
            switch middle {
            case let .figures(figures):
                ViewThatFits {
                    ForEach(
                        Self.fits.filter { !($0.words == .beside && set != nil && under == set) },
                        id: \.self,
                    ) { fit in
                        Group {
                            if fit.words == .beside {
                                beside(figures, scale: fit.scale)
                            } else {
                                under(figures, scale: fit.scale)
                                    .preference(key: WordsUnder.self, value: set)
                            }
                        }
                        // To the words' baseline, so the digits center, not the room under a
                        // "p" (`SetPage.keyGap`).
                        .ppWatchCutBelowBaseline()
                    }
                }
                .onPreferenceChange(WordsUnder.self) { set in
                    if let set { under = set }
                }
            case let .count(label, time):
                // Its word over it while the count shrinks two steps at most; with less room,
                // the count alone, as large as fits.
                ViewThatFits {
                    ForEach(Self.countFits, id: \.self) { fit in
                        if fit.words == .over {
                            labeled(label, time, scale: fit.scale)
                        } else {
                            count(time, scale: fit.scale)
                                .accessibilityLabel(Text(verbatim: "\(label), \(time)"))
                        }
                    }
                }
            case let .timed(time):
                ShrunkToFit { scale in
                    count(time, scale: scale * countScale)
                }
            case let .allLogged(count, detail):
                // Fitted high only, so its words are measured at the page's width: fitted
                // across too, they were measured with no width, two lines' height on one, and
                // the count sat high.
                ShrunkToFit(in: .vertical) { scale in
                    VStack(alignment: .leading, spacing: Self.detailGap) {
                        big(count, scale: scale)
                        wrapping(detail)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .watchAnimation(WatchMotion.change, value: isQuiet)
    }

    /// A count under its word, "Rest" or "Start in".
    private func labeled(_ label: String, _ time: String, scale: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: Self.labelGap) {
            small(label)
                // Cut to its letters' height, as the digits are: the caption over it is as far
                // from its ink as from the figures' on a set.
                .ppWatchDigits(.unit)
            count(time, scale: scale)
        }
        .preference(key: CountLabeled.self, value: true)
    }

    /// Each number with its word after it, on the number's baseline; a two-line word's second
    /// line on it, its first above.
    private func beside(_ figures: [PlanFigure], scale: CGFloat) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: Self.pairGap) {
            ForEach(figures.indices, id: \.self) { index in
                let figure = figures[index]
                HStack(alignment: .lastTextBaseline, spacing: Self.besideGap * scale) {
                    number(figure.number, scale: scale)
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(figure.unitLines, id: \.self) { line in
                            small(line)
                        }
                    }
                }
                .modifier(touch(figure, at: index))
            }
        }
    }

    private func under(_ figures: [PlanFigure], scale: CGFloat) -> some View {
        HStack(alignment: .top, spacing: Self.figureGap * scale) {
            ForEach(figures.indices, id: \.self) { index in
                let figure = figures[index]
                VStack(alignment: .leading, spacing: Self.wordGap) {
                    number(figure.number, scale: scale)
                    small(figure.unit)
                }
                .modifier(touch(figure, at: index))
            }
        }
    }

    /// The figure at `index` for touch and VoiceOver, its words from the face; as shown where it
    /// has none, as for figures a launch option sets.
    private func touch(_ figure: PlanFigure, at index: Int) -> FigureTouch {
        let part = turns.indices.contains(index) ? turns[index] : nil
        return FigureTouch(
            spoken: spokenFigures.indices.contains(index)
                ? spokenFigures[index] : "\(figure.number) \(figure.unit)",
            part: part,
            name: turnNames.indices.contains(index) ? turnNames[index] : "",
            isTaken: part != nil && part == taken,
            tap: tapFigure,
            step: stepFigure,
        )
    }

    /// A figure's number, rolling as the phone or VoiceOver changes it, and changing at once
    /// under the crown, to keep up with it; with Reduce Motion, at once always.
    private func number(_ text: String, scale: CGFloat) -> some View {
        big(text, scale: scale)
            .contentTransition(reduceMotion ? .identity : .numericText())
            .watchAnimation(taken == nil ? .roll : nil, value: text)
    }

    private func big(_ text: String, scale: CGFloat) -> some View {
        Text(text)
            .ppWatchDigits(.figure, scale: scale)
            .dimForeground(
                .pp(isQuiet ? .textSecondary : .textPrimary),
                dimmed: .pp(.textSecondary),
            )
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }

    /// A count's time, rolling as it changes; with Reduce Motion, at once, as on the phone.
    private func count(_ text: String, scale: CGFloat) -> some View {
        big(text, scale: scale)
            .contentTransition(reduceMotion ? .identity : .numericText(value: countLeft ?? 0))
            .watchAnimation(SetMotion.restRoll, value: countLeft)
    }

    private func small(_ text: String) -> some View {
        Text(text)
            .ppWatchFont(.unit)
            .foregroundStyle(Color.pp(.textSecondary))
            .lineLimit(1)
    }

    /// Words under a figure that may run longer than it, "sets done in 08:03": on two lines
    /// where one is too narrow, cut short only past two, and never what shrinks the figure to
    /// fit across, only to fit high.
    private func wrapping(_ text: String) -> some View {
        Text(text)
            .ppWatchFont(.unit)
            .foregroundStyle(Color.pp(.textSecondary))
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
            // Cut at its last baseline, so the key's least gap is from its ink (`SetPage`).
            .ppWatchCutBelowBaseline()
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Whether the middle shows a count under its word, "Rest" or "Start in", rather than alone:
/// the set page puts the heart rate on that word's line where the caption has no room for it.
struct CountLabeled: PreferenceKey {
    static let defaultValue = false

    static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = value || nextValue()
    }
}

/// The set whose figures have their words under them (`WatchMiddle.under`); nil with them beside.
private struct WordsUnder: PreferenceKey {
    static let defaultValue: PlannedSet? = nil

    static func reduce(value: inout PlannedSet?, nextValue: () -> PlannedSet?) {
        value = value ?? nextValue()
    }
}

/// The sizes `ShrunkToFit` tries, and the figures with their words under, largest first.
private let shrinkSteps: [CGFloat] = [1, 0.92, 0.84, 0.76, 0.68, 0.6]

/// `content` drawn at the largest of a few steps down from its full size that fits the room it
/// is given, wide and high, so figures side by side shrink by the same, and a page whose words
/// take two lines on a small screen keeps its key in place; past the last step, each text
/// shrinks on its own (`minimumScaleFactor`) rather than be cut short. Fitted in `axes`; in
/// one, the other's room is given as it is, so words that wrap are measured at their width.
struct ShrunkToFit<Content: View>: View {
    let axes: Axis.Set
    let content: (CGFloat) -> Content

    init(
        in axes: Axis.Set = [.horizontal, .vertical],
        @ViewBuilder content: @escaping (CGFloat) -> Content,
    ) {
        self.axes = axes
        self.content = content
    }

    var body: some View {
        ViewThatFits(in: axes) {
            ForEach(shrinkSteps, id: \.self) { scale in
                content(scale)
            }
        }
    }
}
