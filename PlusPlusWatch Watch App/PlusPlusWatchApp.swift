import Health
import Session
import SwiftUI
import WorkoutStore

/// The Watch app: one workout in progress, followed and logged from the wrist, with the phone.
/// It draws on the Watch's own black with PlusPlus's dark colors; the phone's look does not
/// reach it yet.
@main
struct PlusPlusWatchApp: App {
    @WKApplicationDelegateAdaptor private var delegate: WatchAppDelegate

    var body: some Scene {
        WindowGroup {
            WatchRoot(workout: delegate.workout)
                .readsScreenCorners()
                .preferredColorScheme(.dark)
        }
        // The phone's queued end wakes the app in the background: the wake ends once it is
        // taken, as one left open spends the app's background time until watchOS ends it.
        .backgroundTask(.watchConnectivity) {
            await WatchQueue.live.drained()
        }
    }
}

/// The idle page with no workout, the workout's pages while one runs, and the finished page
/// after.
struct WatchRoot: View {
    let workout: WatchWorkout
    private let options = WatchLaunchOptions.current
    /// Wrist down by `-watchDimEvery`'s beat.
    @State private var beatDim = false
    /// `-watchHeartWait`'s wait over.
    @State private var heartWaitOver = false
    /// Whether the app has been up long enough to say no workout runs (`OpeningPage`).
    @State private var hasSettled = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        content
            // In the background the idle page goes, so the picture watchOS brings the app back
            // on is the large "++" too. A lowered wrist is not the background, and keeps it.
            .task(id: scenePhase == .background) {
                hasSettled = false
                guard scenePhase != .background,
                      await (try? Task.sleep(for: OpeningPage.wait)) != nil else { return }
                hasSettled = true
            }
    }

    private var content: some View {
        #if DEBUG
        Group {
            if let fixture = options.fixture {
                fixturePages(fixture)
            } else {
                running
                    .onAppear {
                        guard workout.live == nil else { return }
                        switch options.state {
                        case "demo": workout.runAlone(WatchFixture.demo)
                        case "supersetDemo": workout.runAlone(WatchFixture.supersetDemo)
                        case "sectionsDemo": workout.runAlone(WatchFixture.sectionsDemo)
                        default: break
                        }
                    }
            }
        }
        .environment(\.forcesDim, options.dim || options.fixture == .dimmed || beatDim)
        .task {
            guard let every = options.dimEvery else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(every))
                beatDim.toggle()
            }
        }
        .task {
            guard let wait = options.heartWait,
                  await (try? Task.sleep(for: .seconds(wait))) != nil else { return }
            heartWaitOver = true
        }
        #else
        running
        #endif
    }

    /// `-watchHeartRate`'s reading, fresh whenever it is read; nil in a release build.
    private var fedHeartRate: HeartRate? {
        #if DEBUG
        options.heartRate.map { HeartRate(beatsPerMinute: $0, at: .distantFuture) }
        #else
        nil
        #endif
    }

    /// The same as a Watch reads it, for a ride's target.
    private func fedHeartRates(at now: Date) -> [HeartRate]? {
        #if DEBUG
        options.heartRate.map { HeartRate.steady($0, until: now) }
        #else
        nil
        #endif
    }

    /// Waiting for `-watchHeartWait`'s seconds, then `-watchHeartRate`'s reading, or none
    /// without one; nil without it, and in a release build.
    private var heldHeartRate: HeartRate.Shown? {
        #if DEBUG
        guard options.heartWait != nil else { return nil }
        guard heartWaitOver else { return .waiting }
        // From long before, so with no reading the wait is over.
        return HeartRate.shown(fedHeartRate, startedAt: .distantPast, at: .now)
        #else
        nil
        #endif
    }

    @ViewBuilder
    private var running: some View {
        if let ended = workout.ended {
            FinishedPage(end: ended) { workout.dismissEnded() }
        } else if let stop = workout.stopped {
            StoppedPage(stop: stop) {
                Task { await workout.continueHere() }
            } close: {
                workout.leaveStopped()
            }
        } else if let live = workout.live, live.workoutSession.isInProgress {
            LiveWorkoutPages(
                live: live,
                heartRate: fedHeartRate ?? workout.heartRate,
                heartRates: fedHeartRates(at: .now) ?? workout.heartRates,
                heldHeartRate: heldHeartRate,
                askToEnd: workout.askToEnd,
                keepGoing: workout.keepGoing,
                turn: workout.turn,
                act: workout.tap,
            )
        } else {
            OpeningPage(
                isStarting: workout.isStarting,
                hasSettled: hasSettled,
                phoneHealth: options.phoneHealth ?? workout.phoneHealth,
            )
        }
    }

    #if DEBUG
    /// A fixed state of the boards, for a screenshot.
    @ViewBuilder
    private func fixturePages(_ fixture: WatchFixture) -> some View {
        let (live, at) = fixture.live
        if fixture == .finished {
            FinishedPage(end: LinkEnd(live.finishing(at: at), at: at), plays: false) { }
        } else if fixture == .takenOver {
            StoppedPage(stop: .anotherApp) { } close: { }
        } else if fixture == .stopped {
            StoppedPage(stop: .unexplained) { } close: { }
        } else {
            LiveWorkoutPages(
                live: live,
                heartRate: fedHeartRate,
                heartRates: fedHeartRates(at: at) ?? [],
                heldHeartRate: heldHeartRate,
                frozenAt: options.freeze ? at : nil,
                page: LiveWorkoutPages.Page(rawValue: options.page ?? "") ?? .set,
                isEnding: fixture == .endChoice,
            ) { _ in }
        }
    }
    #endif
}

/// The workout's three pages, swiped between: its time, the set, and the whole workout. Read
/// each second of its clock, or once at `frozenAt`.
///
/// Wrist up, the second comes from a task (`keepTime()`), so a change it brings (a rest run out,
/// "Start in" over) is an ordinary update, which plays the pages' swaps and moves: a
/// `TimelineView`'s redraw disables the animations of views it inserts and removes. Wrist down,
/// where nothing moves, a `TimelineView` draws it, as the system needs to update the screen
/// then. It is one `TimelineView` either way, its schedule ticking only wrist down
/// (`WristSchedule`), so the wrist's move keeps the pages, the page shown, and the list's
/// scroll, and only their look crossfades (`WatchMotion.dimFade`).
struct LiveWorkoutPages: View {
    enum Page: String {
        case time
        case set
        case list
    }

    let live: LiveWorkout
    /// The newest heart rate reading, shown on the set and time pages while fresh, and the
    /// workout waiting for its first (`HeartRate.shown(_:startedAt:at:)`).
    var heartRate: HeartRate?
    /// Every reading kept, which a ride's target is judged by.
    var heartRates: [HeartRate] = []
    /// What to show of the heart rate in its place, for a recording (`-watchHeartWait`).
    var heldHeartRate: HeartRate.Shown?
    var frozenAt: Date?
    @State var page = Page.set
    @State var isEnding = false
    /// End was tapped, and its choice shows; then it was put away, unanswered (`EndAsk`).
    var askToEnd: () -> Void = { }
    var keepGoing: () -> Void = { }
    /// The crown turned a number of a set by steps.
    var turn: (PlanPart, PlannedSet, Int) -> Void = { _, _, _ in }
    let act: (LiveWorkoutAction) -> Void
    @Environment(\.forcesDim) private var forcesDim
    /// The last second of the workout's clock, wrist up.
    @State private var second = Date.now
    /// The number of the current set the crown has.
    @State private var taken: TakenNumber?
    @State private var follower = KeptFollower()
    @Environment(\.isLuminanceReduced) private var isWristDown
    @Environment(\.locale) private var locale

    var body: some View {
        let start = live.workoutSession.clockStart
        let isStill = isWristDown || forcesDim
        TimelineView(WristSchedule(start: start, ticks: isStill && frozenAt == nil)) { context in
            // Wrist up, the task's second, or the moment the wrist came up until the task has
            // set it, so what changed while it was down is drawn at once.
            pages(at: frozenAt ?? (isStill ? context.date : max(second, context.date)))
        }
        .task(id: Clock(start: start, isStill: isStill)) {
            if frozenAt == nil, !isStill {
                await keepTime()
            }
        }
        .onChange(of: isStill) {
            // A lowered wrist brushes the crown.
            taken = nil
        }
    }

    /// What the wrist-up clock restarts on.
    private struct Clock: Equatable {
        let start: Date
        let isStill: Bool
    }

    /// Sets `second` to now, drawn settled, then to each whole second of the clock as it comes.
    private func keepTime() async {
        var settled = Transaction()
        settled.disablesAnimations = true
        withTransaction(settled) { second = .now }
        let start = live.workoutSession.clockStart
        while !Task.isCancelled {
            let next = start
                .addingTimeInterval(Date.now.timeIntervalSince(start).rounded(.down) + 1)
            try? await Task.sleep(for: .seconds(max(0, next.timeIntervalSinceNow)))
            guard !Task.isCancelled else { return }
            second = next
        }
    }

    private func pages(at date: Date) -> some View {
        TabView(selection: Binding { page } set: { turned(to: $0) }) {
            timePage(at: date)
                .tag(Page.time)
            setPage(at: date)
                .tag(Page.set)
            ListPage(name: live.watchTimePage(at: date).name, rows: live.watchList())
                .tag(Page.list)
        }
        .tabViewStyle(.page)
    }

    /// A swipe to another page puts End's choice away, and the workout runs on.
    private func turned(to page: Page) {
        guard page != self.page else { return }
        self.page = page
        taken = nil
        leaveEnding()
    }

    private func leaveEnding() {
        guard isEnding else { return }
        isEnding = false
        keepGoing()
    }

    @ViewBuilder
    private func timePage(at date: Date) -> some View {
        let time = live.watchTimePage(at: date)
        if isEnding {
            EndChoicePage(
                offersFinish: time.offersFinish,
                keepGoing: leaveEnding,
                finish: { act(.finish) },
                discard: { act(.discard) },
            )
        } else {
            TimePage(page: time, heartRate: shownHeartRate(at: date)) {
                act(time.isPaused ? .resume : .pause)
            } end: {
                askToEnd()
                isEnding = true
            }
        }
    }

    @ViewBuilder
    private func setPage(at date: Date) -> some View {
        if let face = live.watchFace(at: date) {
            SetPage(
                face: face,
                heartRate: shownHeartRate(at: date),
                hold: live.heartRateHold(heartRates, by: follower, at: date, locale: locale),
                turning: turning(on: face),
            ) { tap in
                act(tap.action(on: live))
            }
        } else {
            IdlePage()
        }
    }

    /// The numbers of `face`'s set, taken and turned.
    private func turning(on face: WatchFace) -> NumberTurning {
        guard let set = face.set else { return NumberTurning() }
        return NumberTurning(taken: $taken) { part in
            live.turns(part, of: set)
        } turn: { part, steps in
            turn(part, set, steps)
        }
    }

    private func shownHeartRate(at date: Date) -> HeartRate.Shown {
        heldHeartRate
            ?? HeartRate.shown(heartRate, startedAt: live.heartRateStart, at: date)
    }
}

/// The pages' timeline: each second of the workout's clock while `ticks` (wrist down), else
/// once, where a task keeps the time (`LiveWorkoutPages.keepTime()`).
private struct WristSchedule: TimelineSchedule {
    let start: Date
    let ticks: Bool

    func entries(from startDate: Date, mode: TimelineScheduleMode) -> AnyIterator<Date> {
        if ticks {
            var entries = PeriodicTimelineSchedule(from: start, by: 1)
                .entries(from: startDate, mode: mode)
            return AnyIterator { entries.next() }
        }
        var once: Date? = startDate
        return AnyIterator {
            defer { once = nil }
            return once
        }
    }
}

extension EnvironmentValues {
    /// Draws wrist down whatever the wrist does, for a screenshot (`-watchDim`) or a recording
    /// (`-watchDimEvery`).
    @Entry var forcesDim = false
}

extension SetPageTap {
    /// The action the key asks of `live`.
    func action(on live: LiveWorkout) -> LiveWorkoutAction {
        switch self {
        case .log, .logEarly: live.currentSet.map { .log($0) } ?? .resume
        case .skipRest: .skipRest
        case .extendRest: .extendRest(by: 15)
        case .finish: .finish
        case .resume: .resume
        }
    }
}
