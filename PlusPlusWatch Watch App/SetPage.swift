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
/// the phone's current exercise does (`WatchMotion`).
struct SetPage: View {
    let face: WatchFace
    let tap: (SetPageTap) -> Void

    var body: some View {
        WatchScreen(clipsUnderClock: true) {
            VStack(alignment: .leading, spacing: 0) {
                header
                    .watchShift(cameBy: face.cameBy, leavesBy: face.leavesBy)
                VStack(alignment: .leading, spacing: 0) {
                    WatchBars(bars: face.bars)
                        .padding(.top, 7)
                    Text(face.caption)
                        .ppWatchFont(.caption)
                        .foregroundStyle(Color.pp(.textSecondary))
                        .contentTransition(.opacity)
                        .watchAnimation(WatchMotion.change, value: face.caption)
                        .padding(.top, 5)
                }
                .watchPart(.progress)
            }
        } middle: {
            WatchMiddle(middle: face.middle, isQuiet: face.isQuiet, countLeft: face.countLeft)
                .watchSwap(on: MiddleKind(face.middle))
                .watchPart(.figures)
        } keys: {
            SetPageKeys(key: face.key, tap: tap)
                .watchPart(.equipment)
        }
        .watchMove(on: face.exercise, alignment: .topLeading)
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

/// The exercise's dot and name. Where the clock comes down to the first line's row (the 49 mm
/// Ultra), the name starts under the clock, full width, on one line where it fits at full size
/// and two where it does not, cut short only past two. Where the clock sits above it (the
/// 40 mm SE), it keeps one line, shrinking and then cut short. Either way the dot centers on the
/// name's first line, and the header's height holds through an exercise, its name being one.
private struct ExerciseHeader: View {
    let name: String
    let dotColor: Color
    @Environment(\.watchClockRoom) private var clockRoom

    var body: some View {
        if clockRoom > 0 {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                dot
                title.lineLimit(2)
            }
            .underClock()
        } else {
            HStack(spacing: 6) {
                dot
                title.lineLimit(1).minimumScaleFactor(0.7)
            }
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
    case timed(of: String)
    case allLogged

    init(_ middle: WatchFace.Middle) {
        switch middle {
        case let .figures(figures): self = .figures(figures)
        case let .count(label, _): self = .count(label: label)
        case let .timed(_, of): self = .timed(of: of)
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
                            .fill(color(of: bars[set][side]))
                            .frame(height: 3)
                    }
                }
            }
        }
        .watchAnimation(WatchMotion.change, value: bars)
        .accessibilityHidden(true)
    }

    private func color(of bar: WatchFace.Bar) -> Color {
        switch bar {
        case .done: .pp(.done)
        case .current: .pp(.accent)
        case .toDo: .pp(.toDo)
        }
    }
}

/// The big middle: the set's numbers over what they count, or a count with its label, at the
/// figure's full size where it fits and shrunk together to fit where it does not
/// (`ShrunkToFit`), a number never cut short. A count's digits roll by its seconds
/// (`countLeft`), down as each goes and up on +15, as the phone's rest does.
struct WatchMiddle: View {
    let middle: WatchFace.Middle
    var isQuiet = false
    var countLeft: Double?
    @Environment(\.isLuminanceReduced) private var isWristDown
    @Environment(\.forcesDim) private var forcesDim
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Between two figures side by side.
    private static let figureGap: CGFloat = 28
    /// Between the digits, cut to their own height (`ppWatchDigits`), and the words over or
    /// under them.
    private static let wordGap: CGFloat = 7

    private var isDimmed: Bool {
        isWristDown || forcesDim
    }

    var body: some View {
        ShrunkToFit { scale in
            switch middle {
            case let .figures(figures):
                HStack(alignment: .top, spacing: Self.figureGap * scale) {
                    ForEach(figures, id: \.self) { figure in
                        VStack(alignment: .leading, spacing: Self.wordGap) {
                            big(figure.number, scale: scale)
                            small(figure.unit)
                        }
                    }
                }
            case let .count(label, time):
                VStack(alignment: .leading, spacing: Self.wordGap) {
                    small(label)
                    count(time, scale: scale)
                }
            case let .timed(time, of):
                VStack(alignment: .leading, spacing: Self.wordGap) {
                    count(time, scale: scale)
                    small(of)
                }
            case let .allLogged(count, detail):
                VStack(alignment: .leading, spacing: Self.wordGap) {
                    big(count, scale: scale)
                    small(detail)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .watchAnimation(WatchMotion.change, value: isQuiet)
    }

    private func big(_ text: String, scale: CGFloat) -> some View {
        Text(text)
            .ppWatchDigits(.figure, scale: scale)
            .foregroundStyle(Color.pp(isQuiet || isDimmed ? .textSecondary : .textPrimary))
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
}

/// `content` drawn at the largest of a few steps down from its full size that fits the width it
/// is given, so figures side by side shrink by the same; past the last step, each text shrinks
/// on its own (`minimumScaleFactor`) rather than be cut short.
struct ShrunkToFit<Content: View>: View {
    private static var steps: [CGFloat] {
        [1, 0.92, 0.84, 0.76, 0.68, 0.6]
    }

    @ViewBuilder let content: (CGFloat) -> Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach(Self.steps, id: \.self) { scale in
                content(scale)
            }
        }
    }
}

#Preview("Set") {
    let (live, now) = WatchFixture.set.live
    if let face = live.watchFace(at: now) {
        SetPage(face: face) { _ in }
            .preferredColorScheme(.dark)
    }
}
