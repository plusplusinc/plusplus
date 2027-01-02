import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// The left page: the workout's name, its time, how far through it is (one bar filling with the
/// sets done, their count under it), the heart rate large in the room above the keys, and Pause
/// and End. Wrist down, the time and the heart rate are gray and the keys are outlines.
struct TimePage: View {
    let page: WatchTimePage
    var heartRate = HeartRate.Shown.noReading
    let pause: () -> Void
    let end: () -> Void

    var body: some View {
        WatchScreen {
            VStack(alignment: .leading, spacing: 0) {
                Text(page.name)
                    .ppWatchFont(.heading)
                    .foregroundStyle(Color.pp(.textPrimary))
                    .lineLimit(1)
                    .clearOfClock()
                ShrunkToFit { scale in
                    Text(page.time)
                        .ppWatchDigits(.time, scale: scale)
                        // Gray wrist down, as the set page's figures are.
                        .dimForeground(
                            .pp(page.isPaused ? .textSecondary : .textPrimary),
                            dimmed: .pp(.textSecondary),
                        )
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        // Its digits roll up as each second goes, as a count's roll down.
                        .contentTransition(.numericText(countsDown: false))
                        .watchAnimation(SetMotion.restRoll, value: page.time)
                }
                // As far under the name's ink as over the bar.
                .padding(.top, 6)
                .padding(.bottom, 9)
                SetsDoneBar(share: page.doneShare, count: page.count, spoken: page.progress)
            }
        } middle: {
            LargeHeartRate(shown: heartRate)
        } keys: {
            KeyPair {
                WatchKey(
                    page.isPaused ? "Continue" : "Pause",
                    isSmall: true,
                    part: .leading,
                    action: pause,
                )
                WatchKey("End", isSmall: true, part: .trailing, action: end)
            }
        }
    }
}

/// End's choice: Discard, a dark key with a red word, beside Finish; with nothing logged, Discard
/// alone, as on the phone (`WorkoutSession.offersFinish`). The workout is paused
/// while it shows (`EndAsk`); swiping to another page puts it away, and the workout runs on, as
/// VoiceOver's scrub and its "Keep going" action do.
struct EndChoicePage: View {
    let offersFinish: Bool
    let keepGoing: () -> Void
    let finish: () -> Void
    let discard: () -> Void

    var body: some View {
        WatchScreen {
            VStack(alignment: .leading, spacing: 4) {
                Text("End workout?")
                    .ppWatchFont(.title)
                    .foregroundStyle(Color.pp(.textPrimary))
                    .clearOfClock()
                Text(
                    offersFinish
                        ? "Finish saves these sets to Log. Discard throws them away."
                        : "Nothing is logged yet.",
                )
                .ppWatchFont(.body)
                .foregroundStyle(Color.pp(.textSecondary))
                .minimumScaleFactor(0.6)
            }
        } keys: {
            // Side by side as Skip and +15 are through a rest.
            KeyPair {
                WatchKey(
                    "Discard",
                    isSmall: true,
                    isDestructive: true,
                    part: offersFinish ? .leading : .whole,
                    action: discard,
                )
                .accessibilityLabel("Discard workout")
                if offersFinish {
                    WatchKey(
                        "Finish",
                        isPrimary: true,
                        isSmall: true,
                        part: .trailing,
                        action: finish,
                    )
                }
            }
        }
        .accessibilityAction(.escape, keepGoing)
        .accessibilityAction(named: "Keep going", keepGoing)
    }
}

/// The right page: the whole workout, scrolled with the crown, opening on the current row in the
/// middle. Each row's detail is its plan as its values read
/// (`WorkoutExercise.value(of:locale:)`). Names and details wrap where one line is too narrow.
/// A line sets each section apart, its name under it. Like a wheel, the rows (the
/// workout's name over them, too) are whole only in the band clear of the clock and the page dots,
/// and shrink and fade as they leave it. The band
/// starts `WatchPage.topInset` down, and under the clock's line where the clock comes down to it
/// (`WatchPage.underClock`), so a long name never runs under the clock, at rest or
/// scrolling past; it ends `WatchPage.listFoot` from the bottom. With Reduce Motion, the rows only
/// fade.
struct ListPage: View {
    let name: String
    let rows: [WatchListRow]

    var body: some View {
        WholeScreen { _, _ in
            ListRows(name: name, rows: rows)
        }
    }
}

/// The list page's rows, as the screen's corners place them (`WholeScreen`).
private struct ListRows: View {
    let name: String
    let rows: [WatchListRow]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.watchClockRoom) private var clockRoom

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 9) {
                    Text(name)
                        .ppWatchFont(.heading)
                        .foregroundStyle(Color.pp(.textPrimary))
                        .fixedSize(horizontal: false, vertical: true)
                        .modifier(LeavesTheBand(fadesOnly: reduceMotion))
                    ForEach(rows) { row in
                        if let section = row.opens {
                            SectionStart(name: section, hasLine: row.id != rows.first?.id)
                                .modifier(LeavesTheBand(fadesOnly: reduceMotion))
                        }
                        HStack(alignment: .firstTextBaseline, spacing: 7) {
                            Circle()
                                .fill(color(of: row.dot))
                                .frame(width: 7, height: 7)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(row.name)
                                    .ppWatchFont(.rowName)
                                    .foregroundStyle(Color.pp(
                                        row.dot == .done ? .textSecondary : .textPrimary,
                                    ))
                                    .fixedSize(horizontal: false, vertical: true)
                                Text(row.detail)
                                    .ppWatchFont(.rowDetail)
                                    .foregroundStyle(Color.pp(.textSecondary))
                                    .fixedSize(horizontal: false, vertical: true)
                                    .accessibilityLabel(row.spokenDetail)
                            }
                        }
                        .modifier(LeavesTheBand(fadesOnly: reduceMotion))
                        .id(row.id)
                    }
                }
                .padding(.horizontal, WatchPage.sideInset)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // The scroll view is the clear band, its rows drawn past it to the screen's edges,
            // so a row's scroll transition plays as it leaves the band.
            .scrollClipDisabled()
            .padding(.top, WatchPage.firstLineTop(clockRoom: clockRoom))
            .padding(.bottom, WatchPage.listFoot)
            .mask { belowClock }
            .onAppear {
                if let current = rows.first(where: { $0.dot == .current }) {
                    proxy.scrollTo(current.id, anchor: .center)
                }
            }
        }
    }

    /// The page below the clock's digits, fading in just above the band: a tall row, still partly
    /// there as its first line passes the clock, would run under them.
    private var belowClock: some View {
        let fade: CGFloat = 6
        return VStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                .frame(height: fade)
                .padding(.top, WatchPage.firstLineTop(clockRoom: clockRoom) - fade)
            Color.black
        }
    }

    private func color(of dot: WatchListRow.Dot) -> Color {
        switch dot {
        case .done: .pp(.done)
        case .current: .pp(.accent)
        case .toDo: .pp(.toDo)
        }
    }
}

/// Where a section starts in the list: a line across, but over the first, and its name, whole,
/// where it has one.
private struct SectionStart: View {
    let name: String
    let hasLine: Bool

    var body: some View {
        if hasLine || !name.isEmpty {
            VStack(alignment: .leading, spacing: 9) {
                if hasLine {
                    Color.pp(.rail).frame(height: 1)
                }
                if !name.isEmpty {
                    Text(name)
                        .ppWatchFont(.rowDetail)
                        .foregroundStyle(Color.pp(.textSecondary))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                }
            }
        }
    }
}

/// A list row, or the list's title, shrinking toward its leading edge and fading as it leaves
/// the list's clear band, as on a wheel: gone by the time a third of it is out; only fading with
/// Reduce Motion.
private struct LeavesTheBand: ViewModifier {
    let fadesOnly: Bool

    func body(content: Content) -> some View {
        let fadesOnly = fadesOnly
        return content.scrollTransition(.interactive, axis: .vertical) { effect, phase in
            let out = min(1, abs(phase.value) * 3)
            return effect
                .scaleEffect(fadesOnly ? 1 : 1 - 0.25 * out, anchor: .leading)
                .opacity(1 - out)
        }
    }
}

/// The Watch's workout session stopped while the workout ran (`WatchStop`): what happened, as
/// far as the Watch was told, and nothing of the phone, which it no longer hears. Continue takes
/// the Watch back, ending another app's workout where one took over; ×, read as Close, leaves
/// it, ending none. No set is taken here until Continue.
struct StoppedPage: View {
    let stop: WatchStop
    let continueHere: () -> Void
    let close: () -> Void

    var body: some View {
        WatchScreen {
            // Whole at the default size on the 40 mm SE; at larger sizes the words scroll with
            // the crown and the keys stay put.
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    Text(stop == .anotherApp ? "Another app took over" : "Stopped on your Watch")
                        .ppWatchFont(.title)
                        .foregroundStyle(Color.pp(.textPrimary))
                        .clearOfClock()
                    Text(detail)
                        .ppWatchFont(.body)
                        .foregroundStyle(Color.pp(.textSecondary))
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } keys: {
            KeyPair(snug: true) {
                // An ×, as the app's other dismissals are, only as wide as it needs on every
                // Watch, so Continue reads as the main key and has room at the largest size.
                WatchKey("×", isSmall: true, part: .leading, action: close)
                    .accessibilityLabel("Close")
                WatchKey(
                    "Continue",
                    isPrimary: true,
                    isSmall: true,
                    part: .trailing,
                    action: continueHere,
                )
            }
        }
    }

    private var detail: LocalizedStringResource {
        stop == .anotherApp
            ? "Continue ends its workout."
            : "Continue to follow your workout again."
    }
}

/// After a finish: the "++", the workout's name, one line, and Done. As it comes up, the phone's
/// finish plays (`FinishBurst`), and once it and its rest are over the page comes in, top first.
struct FinishedPage: View {
    let end: LinkEnd
    /// Plays the finish as the page comes up: off for a screenshot of the page at rest.
    var plays = true
    let done: () -> Void
    /// The finishes played, which starts the burst and the page's arrival once as it comes up.
    @State private var finishes = 0

    var body: some View {
        WatchScreen {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: "++")
                    .ppWatchFont(.mark)
                    .foregroundStyle(Color.pp(.accent))
                    .accessibilityHidden(true)
                    .finishArrival(.progress, trigger: finishes)
                    .overlay(alignment: .leading) {
                        FinishBurst(trigger: finishes)
                    }
                VStack(alignment: .leading, spacing: 0) {
                    Text(end.name)
                        .ppWatchFont(.title)
                        .foregroundStyle(Color.pp(.textPrimary))
                        .lineLimit(1)
                        .padding(.top, 6)
                    Text(end.summary())
                        .ppWatchFont(.caption)
                        .foregroundStyle(Color.pp(.textSecondary))
                        .minimumScaleFactor(0.6)
                        .padding(.top, 2)
                }
                .finishArrival(.figures, trigger: finishes)
            }
        } keys: {
            WatchKey("Done", isPrimary: true, action: done)
                .finishArrival(.keys, trigger: finishes)
        }
        .onAppear {
            if plays {
                finishes += 1
            }
        }
    }
}
