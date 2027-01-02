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
/// and plan under its bars on one line, or its place alone where both don't fit, its weight
/// always, through "Start in" too. As that rest ends, "next" fades and the dot turns green, the
/// name staying where it is. As a section starts, its name shows alone over the middle for
/// `WatchFace.openingLength`, or until a key is tapped (`SectionName`), the middle and the keys as
/// they are; then the exercise's words fade in.
struct SetPage: View {
    let face: WatchFace
    /// The heart rate at the trailing inset (`captionLine`, `CaptionHeartRate`).
    var heartRate = HeartRate.Shown.noReading
    /// The heart rate against a ride's target, while its set runs (`MiddleOverBar`).
    var hold: HeartRateHold?
    /// The set's numbers, tapped and then changed by the crown (`TakenNumber`).
    var turning = NumberTurning()
    let tap: (SetPageTap) -> Void
    @State private var fit = CaptionFit()
    /// The width on one line of each way the caption can show but the last, by its words.
    @State private var captionWidths: [String: CGFloat] = [:]
    /// Whether the count shows its word over it (`CountLabeled`), the line the heart rate under
    /// the caption goes on.
    @State private var countLabeled = false
    /// Whether the ride's bar has room, and so shows.
    @State private var barShown = false
    /// The sections whose names have shown, each once in a time through the workout.
    @State private var opened: Set<WatchFace.Opening.Start> = []

    var body: some View {
        let opening = face.opening.flatMap { opened.contains($0.id) ? nil : $0 }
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
                        // The first caption measured is drawn at once, not faded to.
                        .transaction(value: isUnmeasured) { $0.animation = nil }
                        // On the runs and the weight's color, which no run holds, so Pause's gray
                        // fades in as the figures' does.
                        .watchAnimation(WatchMotion.change, value: shownRuns)
                        .watchAnimation(WatchMotion.change, value: face.isQuiet)
                        // Its digits have no descenders, so the middle centers by its ink.
                        .ppWatchCutBelowBaseline()
                        .padding(.top, 4)
                }
                .watchPart(.progress)
            }
            .modifier(GivesWay(isAway: opening != nil))
        } middle: {
            MiddleOverBar(hold: hold) { countScale in
                WatchMiddle(
                    middle: middle,
                    set: face.set,
                    isQuiet: face.isQuiet,
                    countLeft: face.countLeft,
                    countScale: countScale,
                    spokenFigures: face.spokenFigures,
                    turns: face.turns,
                    turnNames: face.turnNames,
                    taken: taken,
                    tapFigure: { turning.tap($0, on: face) },
                    stepFigure: turning.turn,
                )
            }
            .onPreferenceChange(RideBarShown.self) { barShown = $0 }
            .onPreferenceChange(CountLabeled.self) { countLabeled = $0 }
            .watchSwap(on: MiddleKind(face))
            .overlay(alignment: Self.underAlignment) { heartRateUnder }
            .watchPart(.figures)
        } keys: {
            SetPageKeys(key: face.key) {
                turning.letGo()
                endOpening()
                tap($0)
            }
            .watchPart(.keys)
        } besideClock: {
            next
                .modifier(GivesWay(isAway: opening != nil))
        } overTop: {
            // Kept, and faded, so it is not a view coming and going in the page's own move.
            if let name = face.opening?.name {
                SectionName(name: name)
                    .modifier(GivesWay(isAway: opening == nil))
                    .allowsHitTesting(false)
                    .watchFadeIn(.progress)
            }
        }
        .watchMove(on: face.exercise, alignment: .topLeading)
        .task(id: face.opening?.id) { await showsOpening() }
        .modifier(CrownPage(face: face, turning: turning))
    }

    /// Tells VoiceOver the section's name as it comes up, and takes it away once it has shown.
    private func showsOpening() async {
        guard let opening = face.opening, !opened.contains(opening.id) else { return }
        AccessibilityNotification.Announcement(opening.name).post()
        try? await Task.sleep(for: .seconds(WatchFace.openingLength), tolerance: .zero)
        if !Task.isCancelled {
            endOpening()
        }
    }

    private func endOpening() {
        if let opening = face.opening {
            opened.insert(opening.id)
        }
    }

    /// The number the crown has.
    private var taken: PlanPart? {
        turning.part(on: face)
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
            .opacity(isUnmeasured ? 0 : 1)
            .fixedSize(horizontal: false, vertical: true)
            .lineLimit(face.fetchesWeight ? 1 : nil)
            .minimumScaleFactor(face.fetchesWeight ? 0.5 : 1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: Self.trailingBaseline) {
                if !heartRateBelow {
                    captionEnd
                }
            }
            .background { lastLineMeasure }
    }

    /// On a new page's first frame, before its captions are measured: none shows, so the
    /// shortest doesn't flash there and then fade to the one that fits.
    private var isUnmeasured: Bool {
        captionWidths.isEmpty && face.captionFits.count > 1
    }

    /// The heart rate; nothing while the ride's bar shows it.
    @ViewBuilder private var captionEnd: some View {
        if shownHold == nil {
            CaptionHeartRate(shown: heartRate)
        }
    }

    private var shownHold: HeartRateHold? {
        barShown ? hold : nil
    }

    private static let trailingBaseline = Alignment(
        horizontal: .trailing,
        vertical: .lastTextBaseline,
    )

    /// The caption and the heart rate measured, hidden, at the caption's width: the room across,
    /// each longer caption's width on one line, the caption as shown's size on one line, the heart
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
            // A view for each caption's words, so a measure is always of those words.
            let captions = face.captionFits.dropLast().map(WatchFace.words(of:))
            ForEach(captions, id: \.self) { words in
                Text(verbatim: words).fixedSize()
                    .onGeometryChange(for: CGFloat.self, of: \.size.width) { width in
                        captionWidths = captionWidths.filter { captions.contains($0.key) }
                        captionWidths[words] = width
                    }
            }
            captionText.fixedSize()
                .onGeometryChange(for: CGSize.self, of: \.size) { fit.oneLine = $0 }
            captionText.tracking(CaptionFit.closeTracking).fixedSize()
                .onGeometryChange(for: CGFloat.self, of: \.size.width) { fit.oneLineClose = $0 }
            captionEnd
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
                .lineLimit(face.fetchesWeight ? 1 : nil)
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { fit.alone = $0 }
            Text("\(captionText) \(String(repeating: "0", count: endDigits + 2))")
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { fit.roomy = $0 }
        }
    }

    private var endDigits: Int {
        shownHold == nil ? heartRate.digits : 0
    }

    private var heartRateBelow: Bool {
        fit.place == .below
    }

    /// Gray, but for the set's number and side, in the color of their bar, and the weight to
    /// fetch, in the figures' white (`CaptionRun`), which has no color of its own in the text and
    /// so takes this one, gray while paused and wrist down as the figures are.
    private var caption: some View {
        captionText
            .ppWatchFont(.caption)
            .dimForeground(
                .pp(face.isQuiet ? .textSecondary : .textPrimary),
                dimmed: .pp(.textSecondary),
            )
            // "Set" and "Paused" show only as the bars and the gray; VoiceOver hears them here.
            .accessibilityLabel(
                face.isQuiet
                    ? face.spokenCaption + ", " + String(localized: "Paused") : face.spokenCaption,
            )
    }

    /// The caption as it shows: the first way that fits on one line, else the shortest
    /// (`WatchFace.captionFits`), which stands in too until the others are measured, a frame
    /// after they first lay out.
    private var shownRuns: [WatchFace.CaptionRun] {
        let ways = face.captionFits
        return ways.first { fit.fits(captionWidths[WatchFace.words(of: $0)]) } ?? ways.last ?? []
    }

    /// The caption, or the target while the ride's bar shows: which set it is, the bars over it
    /// say then, and VoiceOver still hears (`caption`).
    private var captionText: Text {
        if let shownHold {
            return RideTargetText.text(shownHold)
        }
        return Self.text(of: shownRuns)
    }

    private static func text(of runs: [WatchFace.CaptionRun]) -> Text {
        runs.reduce(Text(verbatim: "")) { caption, run in
            let text = Text(verbatim: run.text)
            guard !run.isWeight else { return Text("\(caption)\(text)") }
            let color = run.bar.map(WatchBars.color(of:)) ?? .pp(.textSecondary)
            return Text("\(caption)\(text.foregroundStyle(color))")
        }
    }

    /// The heart rate on the row under the caption, at the trailing inset, on the line of the
    /// middle's first words, "Rest" or "Start in". A middle that starts with its figures, or a
    /// count shown alone for room, has no such row, and the heart rate there would cross them,
    /// so it is left off: on the 40 mm SE, a set done a side at a time with a reading ("2 of 3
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
