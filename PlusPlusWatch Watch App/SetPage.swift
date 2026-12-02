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
    /// The heart rate at the trailing inset (`captionLine`, `CaptionHeartRate`).
    var heartRate = HeartRate.Shown.noReading
    let tap: (SetPageTap) -> Void
    @State private var fit = CaptionFit()
    /// Whether the count shows its word over it (`CountLabeled`), the line the heart rate under
    /// the caption goes on.
    @State private var countLabeled = false
    @State private var nextFit = NextFit()

    var body: some View {
        WatchScreen(clipsUnderClock: true, keyGap: keyGap) {
            top
        } middle: {
            Group {
                if face.isNext {
                    // Empty: the count is at the top, over the exercise coming next.
                    Color.clear.frame(height: 0)
                } else {
                    WatchMiddle(middle: middle, isQuiet: face.isQuiet, countLeft: face.countLeft)
                        .onPreferenceChange(CountLabeled.self) { countLabeled = $0 }
                }
            }
            .watchSwap(on: face.isNext ? MiddleKind.none : MiddleKind(face.middle))
            .overlay(alignment: Self.underAlignment) { heartRateUnder }
            .watchPart(.figures)
        } keys: {
            SetPageKeys(key: face.key, tap: tap)
                .watchPart(.equipment)
                .modifier(KeysTop { nextFit.keysTop = $0 })
        }
        .watchMove(on: face.exercise, alignment: .topLeading)
    }

    /// Through a rest before another exercise, the lines left out where the top and the keys
    /// don't both fit: none elsewhere.
    private var drops: Int {
        face.isNext ? nextFit.drops : 0
    }

    /// The name, its bars, and its caption; through a rest before another exercise, under the
    /// count, with "next" before the name and the plan under the caption. As the rest ends the
    /// count goes and the rest moves up into its place, the one motion of the page's within an
    /// exercise; with Reduce Motion, the two crossfade.
    private var top: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                if face.isNext {
                    WatchMiddle(
                        middle: face.middle,
                        isQuiet: face.isQuiet,
                        countLeft: face.countLeft,
                    )
                    // At its size in the middle: offered only the top's share of the page, it
                    // shrank a step.
                    .fixedSize(horizontal: false, vertical: true)
                    // With the caption left out for room, the heart rate on "Rest"'s line.
                    .overlay(alignment: Self.underAlignment) {
                        if drops > 1 {
                            CaptionHeartRate(shown: heartRate)
                        }
                    }
                    .padding(.bottom, Self.countGap)
                    // Going up as it fades, ahead of the name coming up into its place, so the
                    // two never cross.
                    .transition(.asymmetric(
                        insertion: .opacity,
                        removal: .opacity.combined(with: .move(edge: .top)),
                    ))
                }
                header
            }
            .watchShift(cameBy: face.cameBy, leavesBy: face.leavesBy)
            VStack(alignment: .leading, spacing: 0) {
                WatchBars(bars: face.bars)
                    // 6 under the ink of a name's descender, "Bench press".
                    .padding(.top, 5.5)
                if drops < 2 {
                    captionLine
                        .contentTransition(.opacity)
                        // On the runs, so Pause's gray fades in as the figures' does.
                        .watchAnimation(WatchMotion.change, value: face.shownRuns)
                        .padding(.top, 4)
                        .onGeometryChange(for: CGFloat.self, of: \.size.height) {
                            nextFit.place = $0
                        }
                        .transition(.opacity)
                }
                if let plan = face.nextPlan, drops < 1 {
                    Text(plan)
                        .ppWatchFont(.caption)
                        .foregroundStyle(Color.pp(.textSecondary))
                        .fixedSize(horizontal: false, vertical: true)
                        .onGeometryChange(for: CGFloat.self, of: \.size.height) {
                            nextFit.plan = $0
                        }
                        .transition(.opacity)
                }
            }
            .watchPart(.progress)
        }
        .underClock()
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(WatchPage.space)) } action: {
            nextFit.top = $0
        }
        .nextTurn(isNext: face.isNext)
    }

    /// Between the count's digits, cut to their height, and "next" under them: the least room
    /// between two parts' ink and a point for a round digit's foot, which leaves the 40 mm room
    /// for the place under the bars.
    private static let countGap = WatchPage.leastInk + 1

    /// The caption, wrapping whole, never cut short, and the heart rate at the page's trailing
    /// inset, never left off for room and never adding height: at the end of the caption's last
    /// line where it fits there, one line or two ("3 × 8/side ×" over "30 lb ♥ 124" on the
    /// 40 mm); else on the row under it, beside "Rest" or "Start in" (`CaptionFit`).
    private var captionLine: some View {
        caption
            .tracking(fit.place == .lineEnd(close: true) ? CaptionFit.closeTracking : 0)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: Self.trailingBaseline) {
                if !heartRateBelow {
                    CaptionHeartRate(shown: heartRate)
                }
            }
            .background { lastLineMeasure }
    }

    private static let trailingBaseline = Alignment(
        horizontal: .trailing,
        vertical: .lastTextBaseline,
    )

    /// The caption and the heart rate measured, hidden, at the caption's width: the room across,
    /// the caption's size on one line, the heart rate's width, and the caption's height with the
    /// heart rate's room after its last line, beside the caption's own height (`CaptionFit`):
    /// as it shows, the number or the outline alone.
    private var lastLineMeasure: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
                .onGeometryChange(for: CGFloat.self, of: \.size.width) { fit.room = $0 }
            captionText.fixedSize()
                .onGeometryChange(for: CGSize.self, of: \.size) { fit.oneLine = $0 }
            captionText.tracking(CaptionFit.closeTracking).fixedSize()
                .onGeometryChange(for: CGFloat.self, of: \.size.width) { fit.oneLineClose = $0 }
            CaptionHeartRate(shown: heartRate)
                // Hidden, so held still as wrist down: its waiting dots don't light in turn
                // unseen, and dimming doesn't change its width.
                .environment(\.forcesDim, true)
                .onGeometryChange(for: CGFloat.self, of: \.size.width) { fit.heartRate = $0 }
            // Measured here, not as drawn, so letters set closer for a caption before it do not
            // hold this one to its height.
            captionText.fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { fit.alone = $0 }
            (captionText + Text(verbatim: " " + String(
                repeating: "0",
                count: heartRate.digits + 2,
            )))
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { fit.roomy = $0 }
        }
        .ppWatchFont(.caption)
        .hidden()
        .accessibilityHidden(true)
    }

    private var heartRateBelow: Bool {
        fit.place == .below
    }

    /// Gray, but for the set's number and side, in the color of their bar (`CaptionRun`).
    private var caption: some View {
        captionText
            .ppWatchFont(.caption)
            // "Set" and "Paused" show only as the bars and the gray; VoiceOver hears them here.
            .accessibilityLabel(face.isQuiet
                ? face.spokenCaption + ", " + String(localized: "Paused") : face.spokenCaption)
    }

    private var captionText: Text {
        face.shownRuns.reduce(Text(verbatim: "")) { caption, run in
            let color = run.bar.map(WatchBars.color(of:)) ?? .pp(.textSecondary)
            return caption + Text(verbatim: run.text).foregroundStyle(color)
        }
    }

    /// The heart rate on the row under the caption, at the trailing inset, on the line of the
    /// middle's first words, "Rest" or "Start in". A middle that starts with its figures, or a
    /// count shown alone for room, has no such row, and the heart rate there would cross them,
    /// so it is left off: on the 40 mm SE, a set done a side at a time with a reading ("2 of 3 ·
    /// Left" leaves room beside it for the outline alone, not the number).
    @ViewBuilder private var heartRateUnder: some View {
        if heartRateBelow, countLabeled, !face.isNext, case .count = face.middle {
            CaptionHeartRate(shown: heartRate)
        }
    }

    private static let underAlignment = Alignment(
        horizontal: .trailing,
        vertical: .firstTextBaseline,
    )

    /// The least room between the middle and the key: `WatchPage.keyClearance` under figures or
    /// a count; under all logged's words, cut at their baseline, the least room between two
    /// parts' ink and half a point for a round digit's foot, "08:03"; with no middle, through a
    /// rest before another exercise, the least gap, the caption's line keeping its own room
    /// under its letters.
    private var keyGap: CGFloat {
        if face.isNext {
            WatchPage.leastGap
        } else if case .allLogged = face.middle {
            WatchPage.leastInk + 0.5
        } else {
            WatchPage.keyClearance
        }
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
        return ExerciseHeader(name: name, dotColor: dotColor, isNext: face.isNext)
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

/// Through a rest before another exercise, how many of the top's last lines go where it and the
/// keys don't both fit: the plan first, then the place (a two-line name, the 40 mm). Worked out
/// from the top as shown with the lines it leaves out added back, so leaving one out doesn't
/// bring it back.
private struct NextFit {
    var keysTop: CGFloat = .infinity {
        didSet { settle() }
    }

    var top: CGRect = .zero {
        didSet { settle() }
    }

    var plan: CGFloat = 0 {
        didSet { settle() }
    }

    var place: CGFloat = 0 {
        didSet { settle() }
    }

    private(set) var drops = 0

    private mutating func settle() {
        // Under the top, the page's least gap over the empty middle and again over the keys.
        let room = keysTop - 2 * WatchPage.leastGap - top.minY
        let whole = top.height + (drops > 0 ? plan : 0) + (drops > 1 ? place : 0)
        let fits = whole <= room ? 0 : whole - plan <= room ? 1 : 2
        if fits != drops {
            drops = fits
        }
    }
}

/// Where the keys' top is when the page above them fits: the page's height less the keys' and
/// the room under them. Their place as laid out is no use, as a top too tall pushes them down.
private struct KeysTop: ViewModifier {
    let action: (CGFloat) -> Void
    @Environment(\.watchKey) private var key

    func body(content: Content) -> some View {
        let bottomInset = key.bottomInset
        content.onGeometryChange(for: CGFloat.self) { proxy in
            (proxy.bounds(of: .named(WatchPage.space))?.height ?? .infinity) - bottomInset
                - proxy.size.height
        } action: { action($0) }
    }
}

/// What the middle shows, apart from a count's time, which runs on each second: a change of it
/// swaps the middle in its slot.
private enum MiddleKind: Hashable {
    /// Nothing: through a rest before another exercise, the count is at the top.
    case none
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

#Preview("Set") {
    let (live, now) = WatchFixture.set.live
    if let face = live.watchFace(at: now) {
        SetPage(face: face) { _ in }
            .readsScreenCorners()
            .preferredColorScheme(.dark)
    }
}
