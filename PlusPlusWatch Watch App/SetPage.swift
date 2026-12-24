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
/// rest between two exercises is on the next one: "next" over its name, its dot gray, its place
/// and plan under its bars on one line, or its place alone where both don't fit. As that rest
/// ends, "next" fades and the dot turns green, the name staying where it is.
struct SetPage: View {
    let face: WatchFace
    /// The heart rate at the trailing inset (`captionLine`, `CaptionHeartRate`).
    var heartRate = HeartRate.Shown.noReading
    /// The set's numbers, tapped and then changed by the crown (`TakenNumber`).
    var turning = NumberTurning()
    let tap: (SetPageTap) -> Void
    @State private var fit = CaptionFit()
    /// The caption whose whole width `fit.whole` holds.
    @State private var wholeMeasured: [WatchFace.CaptionRun] = []
    /// Whether the count shows its word over it (`CountLabeled`), the line the heart rate under
    /// the caption goes on.
    @State private var countLabeled = false

    var body: some View {
        WatchScreen(clipsUnderClock: true, topGap: WatchPage.captionGap, keyGap: keyGap) {
            VStack(alignment: .leading, spacing: 0) {
                header
                    .watchShift(cameBy: face.cameBy, leavesBy: face.leavesBy)
                VStack(alignment: .leading, spacing: 0) {
                    WatchBars(bars: face.bars)
                        // 6 under the ink of a name's descender, "Bench press".
                        .padding(.top, 5.5)
                    captionLine
                        .contentTransition(.opacity)
                        // On the runs, so Pause's gray fades in as the figures' does.
                        .watchAnimation(WatchMotion.change, value: shownRuns)
                        // Its digits have no descenders, so the middle centers by its ink.
                        .ppWatchCutBelowBaseline()
                        .padding(.top, 4)
                }
                .watchPart(.progress)
            }
        } middle: {
            WatchMiddle(
                middle: middle,
                isQuiet: face.isQuiet,
                countLeft: face.countLeft,
                spokenFigures: face.spokenFigures,
                turns: face.turns,
                taken: taken,
                tapFigure: { turning.tap($0, on: face) },
                stepFigure: turning.turn,
            )
            .onPreferenceChange(CountLabeled.self) { countLabeled = $0 }
            .watchSwap(on: MiddleKind(face))
            .overlay(alignment: Self.underAlignment) { heartRateUnder }
            .watchPart(.figures)
        } keys: {
            SetPageKeys(key: face.key) {
                letGo()
                tap($0)
            }
            .watchPart(.keys)
        } besideClock: {
            next
        }
        .watchMove(on: face.exercise, alignment: .topLeading)
        .contentShape(Rectangle())
        .gesture(TapGesture().onEnded(letGo), isEnabled: taken != nil)
        .background {
            if let taken {
                CrownTurn(
                    range: turning.range(taken),
                    turn: { turning.turn(taken, $0) },
                    letGo: letGo,
                )
                // The crown's place is a number's own.
                .id(taken)
            }
        }
    }

    /// The number the crown has.
    private var taken: PlanPart? {
        turning.part(on: face)
    }

    private func letGo() {
        turning.taken.wrappedValue = nil
    }

    /// "next", over the name beside the clock, through the rest before the exercise: there, so
    /// the name and its gray dot sit where they will when its set is up, and as the rest ends
    /// "next" fades as the dot turns green, nothing moving. It arrives with the bars. Its row
    /// holds one line, the word shrinking at the largest text sizes rather than rising into the
    /// screen's corner; VoiceOver hears it with the name (`header`).
    private var next: some View {
        Text("next")
            .ppWatchFont(.caption)
            .foregroundStyle(Color.pp(.textSecondary))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .opacity(face.isNext ? 1 : 0)
            .accessibilityHidden(true)
            .watchAnimation(WatchMotion.change, value: face.isNext)
            .watchPart(.progress)
    }

    /// The caption, wrapping whole, never cut short, and the heart rate at the page's trailing
    /// inset, never left off for room and never adding height: at the end of the caption's last
    /// line where it fits there, one line or two (a side's caption at a larger text
    /// size); else on the row under it, beside "Rest" or "Start in" (`CaptionFit`).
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
    /// the whole caption's width on one line, the caption as shown's size on one line, the heart
    /// rate's width, and the caption's height with the heart rate's room after its last line,
    /// beside the caption's own height (`CaptionFit`): as it shows, the number or the outline
    /// alone. Those on one line are measured apart from those at the caption's width: a `ZStack`
    /// gives its flexible views the room of its widest, so a caption wider than its line,
    /// measured beside them, widened the room and the wrapped heights to its own width.
    private var lastLineMeasure: some View {
        Color.clear
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { fit.room = $0 }
            .background(alignment: .topLeading) { oneLineMeasure }
            .background(alignment: .topLeading) { wrappedMeasure }
            .ppWatchFont(.caption)
            .hidden()
            .accessibilityHidden(true)
    }

    private var oneLineMeasure: some View {
        ZStack(alignment: .topLeading) {
            if face.captionRuns.contains(where: \.fitsOrGoes) {
                let whole = face.shownRuns
                Self.text(of: whole).fixedSize()
                    .onGeometryChange(for: CGFloat.self, of: \.size.width) { width in
                        fit.whole = width
                        wholeMeasured = whole
                    }
                    // New for each caption, so its first measure says which caption it is.
                    .id(whole)
            }
            captionText.fixedSize()
                .onGeometryChange(for: CGSize.self, of: \.size) { fit.oneLine = $0 }
            captionText.tracking(CaptionFit.closeTracking).fixedSize()
                .onGeometryChange(for: CGFloat.self, of: \.size.width) { fit.oneLineClose = $0 }
            CaptionHeartRate(shown: heartRate)
                // Hidden, so held still as wrist down: its waiting dots don't light in turn
                // unseen, and dimming doesn't change its width.
                .environment(\.forcesDim, true)
                .onGeometryChange(for: CGFloat.self, of: \.size.width) { fit.heartRate = $0 }
        }
    }

    private var wrappedMeasure: some View {
        ZStack(alignment: .topLeading) {
            // Measured here, not as drawn, so letters set closer for a caption before it do not
            // hold this one to its height.
            captionText.fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { fit.alone = $0 }
            Text("\(captionText) \(String(repeating: "0", count: heartRate.digits + 2))")
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { fit.roomy = $0 }
        }
    }

    private var heartRateBelow: Bool {
        fit.place == .below
    }

    /// Gray, but for the set's number and side, in the color of their bar (`CaptionRun`).
    private var caption: some View {
        captionText
            .ppWatchFont(.caption)
            // "Set" and "Paused" show only as the bars and the gray; VoiceOver hears them here.
            .accessibilityLabel(
                face.isQuiet
                    ? face.spokenCaption + ", " + String(localized: "Paused") : face.spokenCaption,
            )
    }

    /// The caption as it shows: the place alone where the place and the plan don't fit on one
    /// line (`CaptionFit.wholeFits`), and until this caption's whole width is measured, which
    /// comes a frame after it first lays out: with an earlier caption's width, it wrapped.
    private var shownRuns: [WatchFace.CaptionRun] {
        face.fittedRuns(wholeFits: wholeMeasured == face.shownRuns && fit.wholeFits)
    }

    private var captionText: Text {
        Self.text(of: shownRuns)
    }

    private static func text(of runs: [WatchFace.CaptionRun]) -> Text {
        runs.reduce(Text(verbatim: "")) { caption, run in
            let color = run.bar.map(WatchBars.color(of:)) ?? .pp(.textSecondary)
            return Text("\(caption)\(Text(verbatim: run.text).foregroundStyle(color))")
        }
    }

    /// The heart rate on the row under the caption, at the trailing inset, on the line of the
    /// middle's first words, "Rest" or "Start in". A middle that starts with its figures, or a
    /// count shown alone for room, has no such row, and the heart rate there would cross them,
    /// so it is left off: on the 40 mm SE, a set done a side at a time with a reading ("2 of 3 ·
    /// Left" leaves room beside it for the outline alone, not the number).
    @ViewBuilder private var heartRateUnder: some View {
        if heartRateBelow, countLabeled, case .count = face.middle {
            CaptionHeartRate(shown: heartRate)
        }
    }

    private static let underAlignment = Alignment(
        horizontal: .trailing,
        vertical: .firstTextBaseline,
    )

    /// The least room between the middle and the key: `WatchPage.keyClearance` under a count;
    /// under figures, cut at their words' baseline, that and the 3 a "p" goes under it; under all
    /// logged's words, cut there too, the least room between two parts' ink and half a point for
    /// a round digit's foot, "08:03".
    private var keyGap: CGFloat {
        switch face.middle {
        case .allLogged: WatchPage.leastInk + 0.5
        case .figures: WatchPage.keyClearance + 3
        case .count, .timed: WatchPage.keyClearance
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
        return ExerciseHeader(name: name, dotColor: dotColor)
            .watchAnimation(WatchMotion.change, value: face.dot)
            // "next" with the name, as it reads over it beside the clock (`next`).
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                face.isNext ? String(localized: "next") + ", " + name : name,
            )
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

/// What the middle shows, apart from a count's time, which runs on each second, and what a set's
/// own numbers were changed to, whose figures change in place: a change of it swaps the middle
/// in its slot.
private enum MiddleKind: Hashable {
    case figures([PlanFigure])
    case count(label: String)
    case timed
    case allLogged

    init(_ face: WatchFace) {
        switch face.middle {
        case .figures: self = .figures(face.plannedFigures)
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

#if DEBUG
#Preview("Set") {
    let (live, now) = WatchFixture.set.live
    if let face = live.watchFace(at: now) {
        SetPage(face: face) { _ in }
            .readsScreenCorners()
            .preferredColorScheme(.dark)
    }
}
#endif
