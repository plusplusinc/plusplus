import DesignSystem
import SwiftUI
import WorkoutStore

/// What a key on the set page asks for. The page only reports it; the app turns it into an
/// action on the workout.
enum SetPageTap: Equatable {
    case log
    case skipRest
    case extendRest
    case logEarly
    case finish
    case resume
}

/// The Watch's center page: the exercise up, its set bars and caption, the big middle (its
/// numbers, or a count), and one key, or Skip and +15 through a rest (`WatchFace`). It moves as
/// the phone's current exercise does (`WatchMotion`): at the log of an exercise's last set, so a
/// rest between two exercises is on the next one, its plan under its bars.
struct SetPage: View {
    let face: WatchFace
    /// The heart rate, "124", at the caption line's end; nil with no fresh reading, where the
    /// caption has the whole line.
    var heartRate: String?
    let tap: (SetPageTap) -> Void

    var body: some View {
        WatchScreen(clipsUnderClock: true) {
            VStack(alignment: .leading, spacing: 0) {
                header
                    .watchShift(cameBy: face.cameBy, leavesBy: face.leavesBy)
                VStack(alignment: .leading, spacing: 0) {
                    WatchBars(bars: face.bars)
                        .padding(.top, 5)
                    captionLine
                        .contentTransition(.opacity)
                        .watchAnimation(WatchMotion.change, value: face.caption)
                        .padding(.top, 4)
                }
                .watchPart(.progress)
            }
        } middle: {
            WatchMiddle(middle: middle, isQuiet: face.isQuiet, countLeft: face.countLeft)
                .watchSwap(on: MiddleKind(face.middle))
                .watchPart(.figures)
        } keys: {
            SetPageKeys(key: face.key, tap: tap)
                .watchPart(.equipment)
        }
        .watchMove(on: face.exercise, alignment: .topLeading)
    }

    /// The caption and, at its end, the heart rate, only where the caption keeps one line beside
    /// it, its letters set a little closer where that is what keeps it ("3 × 8/side × 30 lb" on
    /// the 49 mm). Where it would cost the caption a line, the heart rate is left off this page
    /// (the time page still shows it) and the caption wraps whole, never cut short, as with no
    /// heart rate: on the 40 mm a third line ran the count into the keys.
    @ViewBuilder private var captionLine: some View {
        if let heartRate {
            ViewThatFits(in: .horizontal) {
                beside(heartRate, tracking: 0)
                beside(heartRate, tracking: Self.closerTracking)
                caption(tracking: 0).fixedSize(horizontal: false, vertical: true)
            }
        } else {
            caption(tracking: 0).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func beside(_ heartRate: String, tracking: CGFloat) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            caption(tracking: tracking).lineLimit(1).fixedSize()
            Spacer(minLength: 4)
            CaptionHeartRate(beats: heartRate)
        }
    }

    /// How much closer the caption's letters set to keep it on one line: 1.2 pt, about a sixth
    /// of the mono face's advance at 13 pt, its letters still apart; at 0.9 pt the 49 mm's
    /// tightest caption still wrapped.
    private static let closerTracking: CGFloat = -1.2

    /// Gray, but for the set's number and side, in the color of their bar (`CaptionRun`).
    private func caption(tracking: CGFloat) -> some View {
        face.captionRuns.filter { !$0.isSpokenOnly }.reduce(Text(verbatim: "")) { caption, run in
            let color = run.bar.map(WatchBars.color(of:)) ?? .pp(.textSecondary)
            return caption + Text(verbatim: run.text).foregroundStyle(color)
        }
        .ppWatchFont(.caption)
        .tracking(tracking)
        // "Set" and "Paused" show only as the bars and the gray; VoiceOver hears them here.
        .accessibilityLabel(face.isQuiet
            ? face.spokenCaption + ", " + String(localized: "Paused") : face.spokenCaption)
    }

    private var middle: WatchFace.Middle {
        #if DEBUG
        if case .figures = face.middle, let figures = WatchLaunchOptions.current.figures {
            return .figures(figures)
        }
        #endif
        return face.middle
    }

    private var header: some View {
        #if DEBUG
        let name = WatchLaunchOptions.current.name ?? face.name
        #else
        let name = face.name
        #endif
        return ExerciseHeader(name: name, dotColor: dotColor)
            .watchAnimation(WatchMotion.change, value: face.dot)
    }

    private var dotColor: Color {
        switch face.dot {
        case .active: .pp(.accent)
        case .done: .pp(.done)
        case .quiet: .pp(.toDo)
        }
    }
}

/// The exercise's dot and name. Where the clock comes down to the first line's row (the 42, 46,
/// and 49 mm), the name starts under the clock, full width. On a screen tall enough for a second
/// line (`WatchPage.nameLines(height:)`, the 46 and 49 mm), it takes one line where it fits at
/// full size and two where it does not, cut short only past two; elsewhere it keeps one line,
/// shrinking and then cut short, as it does where the clock sits above it (the 40 mm SE). Either
/// way the dot centers on the name's first line, the name takes its height whatever the page
/// offers, and the header's height holds through an exercise, its name being one.
private struct ExerciseHeader: View {
    let name: String
    let dotColor: Color
    @Environment(\.watchClockRoom) private var clockRoom
    @Environment(\.watchNameLines) private var nameLines

    var body: some View {
        if nameLines > 1 {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                dot
                title.lineLimit(nameLines).fixedSize(horizontal: false, vertical: true)
            }
            .underClock()
        } else {
            HStack(spacing: 6) {
                dot
                title.lineLimit(1).minimumScaleFactor(0.7)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .underClock()
        }
    }

    private var title: some View {
        Text(name)
            .ppWatchFont(.title)
            .foregroundStyle(Color.pp(.textPrimary))
    }

    /// A line of the title's height, holding the dot at its center, so the dot sits on the
    /// name's first line at any text size.
    private var dot: some View {
        Text(verbatim: " ")
            .ppWatchFont(.title)
            .hidden()
            .frame(width: 7)
            .overlay {
                Circle()
                    .fill(dotColor)
                    .frame(width: 7, height: 7)
            }
            .accessibilityHidden(true)
    }
}

/// What the middle shows, apart from a count's time, which runs on each second: a change of it
/// swaps the middle in its slot.
private enum MiddleKind: Hashable {
    case figures([PlanFigure])
    case count(label: String)
    case timed
    case allLogged

    init(_ middle: WatchFace.Middle) {
        switch middle {
        case let .figures(figures): self = .figures(figures)
        case let .count(label, _): self = .count(label: label)
        case .timed: self = .timed
        case .allLogged: self = .allLogged
        }
    }
}

/// The exercise's set bars, full width: one a set, or a pair for a set done a side at a time.
/// A bar's color fades on the change that turns it.
struct WatchBars: View {
    let bars: [[WatchFace.Bar]]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(bars.indices, id: \.self) { set in
                HStack(spacing: 2) {
                    ForEach(bars[set].indices, id: \.self) { side in
                        Capsule()
                            .fill(Self.color(of: bars[set][side]))
                            .frame(height: 3)
                    }
                }
            }
        }
        .watchAnimation(WatchMotion.change, value: bars)
        .accessibilityHidden(true)
    }

    static func color(of bar: WatchFace.Bar) -> Color {
        switch bar {
        case .done: .pp(.done)
        case .current: .pp(.accent)
        case .toDo: .pp(.toDo)
        }
    }
}

/// The big middle: the set's numbers, each with what it counts on its line, "10 reps  135 lb",
/// at the figure's full size or shrunk together down to `besideFloor`, whichever is the largest
/// that fits across; a per-side word in two short lines beside its number, "lb" over "/side".
/// Where even the floor does not fit (a narrower watch, longer numbers, larger text), each
/// number goes over its word instead, as a count and its label do, at full size where it fits
/// and shrunk together to fit where it does not (`ShrunkToFit`), a number never cut short. A
/// count's digits roll by its seconds (`countLeft`), down as each goes and up on +15, as the
/// phone's rest does.
struct WatchMiddle: View {
    let middle: WatchFace.Middle
    var isQuiet = false
    var countLeft: Double?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The smallest share of the figure's full size the numbers shrink to, to keep their words
    /// beside them; below it, the words go under.
    static let besideFloor: CGFloat = 0.7
    /// The sizes tried with the words beside, largest first, down to the floor.
    private static let besideSteps: [CGFloat] = [1, 0.95, 0.9, 0.85, 0.8, 0.75]
        .filter { $0 > besideFloor } + [besideFloor]
    /// The figures' ways to draw, in the order tried: words beside at each step, then under.
    private static let fits = besideSteps.map { Fit(isBeside: true, scale: $0) }
        + shrinkSteps.map { Fit(isBeside: false, scale: $0) }

    private struct Fit: Hashable {
        let isBeside: Bool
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

    var body: some View {
        Group {
            if case let .figures(figures) = middle {
                ViewThatFits {
                    ForEach(Self.fits, id: \.self) { fit in
                        if fit.isBeside {
                            beside(figures, scale: fit.scale)
                        } else {
                            under(figures, scale: fit.scale)
                        }
                    }
                }
            } else {
                ShrunkToFit { scale in
                    others(scale: scale)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .watchAnimation(WatchMotion.change, value: isQuiet)
    }

    /// Each number with its word after it, on the number's baseline; a two-line word's second
    /// line on it, its first above.
    private func beside(_ figures: [PlanFigure], scale: CGFloat) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: Self.pairGap) {
            ForEach(figures, id: \.self) { figure in
                HStack(alignment: .lastTextBaseline, spacing: Self.besideGap * scale) {
                    big(figure.number, scale: scale)
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(figure.unitLines, id: \.self) { line in
                            small(line)
                        }
                    }
                }
            }
        }
    }

    private func under(_ figures: [PlanFigure], scale: CGFloat) -> some View {
        HStack(alignment: .top, spacing: Self.figureGap * scale) {
            ForEach(figures, id: \.self) { figure in
                VStack(alignment: .leading, spacing: Self.wordGap) {
                    big(figure.number, scale: scale)
                    small(figure.unit)
                }
            }
        }
    }

    @ViewBuilder private func others(scale: CGFloat) -> some View {
        switch middle {
        case let .figures(figures):
            under(figures, scale: scale)
        case let .count(label, time):
            VStack(alignment: .leading, spacing: Self.wordGap) {
                small(label)
                count(time, scale: scale)
            }
        case let .timed(time):
            count(time, scale: scale)
        case let .allLogged(count, detail):
            VStack(alignment: .leading, spacing: Self.wordGap) {
                big(count, scale: scale)
                wrapping(detail)
            }
        }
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
    /// fit across.
    private func wrapping(_ text: String) -> some View {
        Text(text)
            .ppWatchFont(.unit)
            .foregroundStyle(Color.pp(.textSecondary))
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
            .frame(minWidth: 0, idealWidth: 0, maxWidth: .infinity, alignment: .leading)
    }
}

/// The sizes `ShrunkToFit` tries, and the figures with their words under, largest first.
private let shrinkSteps: [CGFloat] = [1, 0.92, 0.84, 0.76, 0.68, 0.6]

/// `content` drawn at the largest of a few steps down from its full size that fits the room it
/// is given, wide and high, so figures side by side shrink by the same, and a page whose words
/// take two lines on a small screen keeps its key in place; past the last step, each text
/// shrinks on its own (`minimumScaleFactor`) rather than be cut short.
struct ShrunkToFit<Content: View>: View {
    @ViewBuilder let content: (CGFloat) -> Content

    var body: some View {
        ViewThatFits {
            ForEach(shrinkSteps, id: \.self) { scale in
                content(scale)
            }
        }
    }
}

#Preview("Set") {
    let (live, now) = WatchFixture.set.live
    if let face = live.watchFace(at: now) {
        SetPage(face: face) { _ in }
            .readsScreenCorners()
            .preferredColorScheme(.dark)
    }
}
