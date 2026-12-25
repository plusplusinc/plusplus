import Calendars
import DesignSystem
import Health
import OSLog
import Reminders
import Session
import SwiftUI
import WorkoutStore

/// Opens the store, and where the app launches (`Store.Launch`) before showing it: the workout,
/// so the title never shows New workout and then the saved name, or, after a finish, the Workouts
/// list with its rows already read. A launch that can't open the store or read what was saved
/// shows `UnreadScreen` instead, and one whose store a newer version saved, `UpdateScreen`.
struct WorkoutLauncher: View {
    @Binding var store: Store?
    let namer: WorkoutNamer
    let resetsStore: Bool

    @State private var session: AppSession?
    /// The link to the Watch, beside the session it follows.
    @State private var link: PhoneLink?
    /// The workout's Live Activity, beside the session it follows.
    @State private var activity: WorkoutActivityKeeper?
    /// A finish's two impacts, held here so they outlive the workout screen, which a finish
    /// with VoiceOver takes away at once.
    @State private var finishBeats = FinishBeats()
    /// Whether the app has been in the background since it was last active, so the Watch is
    /// asked for what it holds as it comes back.
    @State private var sceneReturn = SceneReturn()
    /// The launch's tries: Try again raises it, which runs the launch again.
    @State private var tries = 0
    /// The try that last failed: while there is one, `UnreadScreen` shows in the workout's place,
    /// and no session is made, so nothing writes, until one succeeds. Try again, or coming back
    /// to the app, starts a try only once the last has failed, one at a time.
    @State private var failedTry: Int?
    /// Whether the store was saved by a newer version of the app: then only `UpdateScreen` shows,
    /// as updating opens it and trying again wouldn't.
    @State private var isSavedByNewerVersion = false
    @Environment(\.weightUnit) private var weightUnit
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        if let session {
            // A workout pushed onto the Workouts screen takes the edge swipe back, and one in
            // progress, a finish's hold and the screen after it, or a row's sheet asked for, keeps
            // the drawer shut: the swipe never begins,
            // and the session refuses any other open. A swipe under way keeps a row's sheet out.
            SideDrawer(
                isOpen: Binding {
                    session.isDrawerOpen
                } set: { isOpen in
                    isOpen ? session.openDrawer() : session.closeDrawer()
                },
                isHeld: Binding { session.isDrawerHeld } set: { session.holdDrawer($0) },
                swipeOpens: !session.screen.isPushed && !session.isDrawerLocked
                    && session.rowSheet == nil,
            ) {
                DrawerMenu(session: session)
            } content: {
                screen(session)
            }
            // A finish's hold before the screen after it is still: no touch reaches the workout's
            // screen, its bar, or the drawer.
            .windowTouchesOff(session.isHeldStill)
            .keepsScreenOn(session.isInProgress)
            // A binding, so a finish redraws only the haptics, not this whole view.
            .finishHaptics($finishBeats)
            // A trip through the drawer that the app leaves partway lands where it was going,
            // closed. Back at the front, Apple Health gets what it is owed, for saving turned
            // on in the Health app or the system's settings meanwhile, the Watch is asked for
            // what it holds, and what is up in the routine is drawn for today, as it is at midnight
            // with the app open.
            // A ruler's value still held saves as the app starts to leave the front: it may not
            // come back. The notification arrives 10 to 20 ms before the scene phase changes
            // (measured on iOS 27.2); both come about 0.3 s after Home is pressed. iOS is asked
            // to hold off suspending the app until every write sent has landed, and apart from
            // them, so none waits for another, until the reminders and the calendar have.
            .onReceive(
                NotificationCenter.default
                    .publisher(for: UIApplication.willResignActiveNotification),
            ) { _ in
                session.saveHeld()
                BackgroundLanding.land("Save edits") { await session.landWritesForLeaving() }
                BackgroundLanding.land("Send reminders") { await session.landReminders() }
                BackgroundLanding.land("Update calendar") { await session.landCalendar() }
            }
            // A ride's target may name one, and they may have changed in the Health app meanwhile.
            .task(id: scenePhase == .active) {
                if scenePhase == .active {
                    await session.health.refreshHeartRateZones()
                }
            }
            .onChange(of: scenePhase) { _, phase in
                // Fed every phase, the background included, or it never knows the app left.
                let comesBack = sceneReturn.comesBack(at: phase)
                if phase != .active {
                    session.finishThroughDrawer()
                } else {
                    session.catchUpHealth()
                    if comesBack {
                        link?.comeForward()
                    }
                    // A rest or count may have moved on while the app was away.
                    activity?.refresh()
                    // Notifications and calendar access may have changed in iOS Settings, and the
                    // calendar in Calendar.
                    Task { await session.reminders.refresh() }
                    session.calendar.refresh()
                    Task {
                        // What stopped a write, such as full storage, may be over.
                        await session.retryWrites()
                        // The region may have changed meanwhile, and the unit with it.
                        await session.useWeightUnit(weightUnit)
                        await session.newDay(weightUnit: weightUnit)
                    }
                }
            }
            .onReceive(
                NotificationCenter.default
                    .publisher(for: UIApplication.significantTimeChangeNotification),
            ) { _ in Task { await session.newDay(weightUnit: weightUnit) } }
        } else if isSavedByNewerVersion {
            UpdateScreen()
        } else {
            Color.pp(.background)
                .ignoresSafeArea()
                .overlay {
                    if failedTry != nil {
                        UnreadScreen(tryAgain: tryAgain)
                    }
                }
                // Coming back to the app tries again too: what stopped it, such as full storage,
                // or a phone not yet unlocked since it restarted, may be over.
                .onChange(of: scenePhase, initial: true) { _, phase in
                    if sceneReturn.comesBack(at: phase) {
                        tryAgain()
                    }
                }
                .task(id: tries) {
                    guard let session = await openSession() else {
                        failedTry = tries
                        return
                    }
                    session.now = now
                    // Read before anything can be added or edited; it is one small row for each
                    // exercise ever set.
                    await session.readLastNumbers()
                    // With a plan, the finishes are read before the first frame, so the line
                    // under the workout up shows with it rather than after; the whole log, its
                    // sets with it, only after.
                    if !session.routine.order.isEmpty, !session.routine.trainingDays.isEmpty {
                        await session.refreshFinishes()
                    }
                    // A timed set that ran out while the app was away is logged, before the
                    // screen opens on the workout.
                    session.catchUp()
                    link = link(to: session)
                    session.followReminderTaps { UIApplication.shared.isCovered }
                    activity = WorkoutActivityKeeper(session: session)
                    // On the Workouts list, after a finish, the list is read before the first
                    // frame, so it never shows empty and then fills.
                    if session.screen == .workouts {
                        await session.refreshRecent(weightUnit: weightUnit)
                        self.session = session
                    } else {
                        self.session = session
                        // Read ahead, so the Workouts screen's first showing has its list.
                        await session.refreshRecent(weightUnit: weightUnit)
                    }
                    await session.refreshLog()
                    // After the first frame, so HealthKit stays off the way to it: a finish
                    // whose save never happened, as with the app closed right after, goes now.
                    session.catchUpHealth()
                    await session.reminders.refresh()
                    session.calendar.refresh()
                }
        }
    }

    @ViewBuilder
    private func screen(_ session: AppSession) -> some View {
        switch session.screen {
        case .workout:
            OpenWorkoutScreen(session: session, namer: namer, finishBeats: $finishBeats)
        case .workouts, .pushedWorkout:
            WorkoutsScreen(session: session, namer: namer, finishBeats: $finishBeats)
        case .routine, .routineWorkout:
            RoutineScreen(session: session, namer: namer, finishBeats: $finishBeats)
        case .log, .workoutSession:
            LogScreen(session: session)
        case .finished:
            FinishedScreen(session: session)
        }
    }

    /// Runs the launch again, once the last try has failed.
    private func tryAgain() {
        guard failedTry == tries else { return }
        tries += 1
    }

    private func link(to session: AppSession) -> PhoneLink {
        #if DEBUG
        if let watch = LaunchOptions.watch(for: session) {
            return PhoneLink(session: session, mirror: watch.mirror, queue: watch.queue)
        }
        #endif
        return PhoneLink(session: session, mirror: .live, queue: .live, awake: awake)
    }

    /// None beside a fake Health, whose permission says nothing about HealthKit's.
    private var awake: AwakeSession {
        #if DEBUG
        LaunchOptions.healthClient == nil ? .live : .unavailable
        #else
        .live
        #endif
    }

    private var healthClient: HealthClient {
        #if DEBUG
        LaunchOptions.healthClient ?? .live
        #else
        .live
        #endif
    }

    /// The system's notifications; none for a launch from an empty store, as the UI tests start,
    /// whose plan is no one's.
    private var reminderClient: ReminderClient {
        #if DEBUG
        resetsStore ? .unavailable : .live
        #else
        .live
        #endif
    }

    /// The phone's calendars; none for a launch from an empty store, for the same reason.
    private var calendarClient: CalendarClient {
        #if DEBUG
        resetsStore ? .unavailable : .live
        #else
        .live
        #endif
    }

    /// Today; in a debug build, `-today` can set another day (`LaunchOptions.today`).
    private var now: () -> Date {
        #if DEBUG
        if let today = LaunchOptions.today {
            return { today }
        }
        #endif
        return { .now }
    }

    /// Opens the store, unless it is open, and a session on what it holds. Nil when either
    /// fails, so the app opens no workout beside what it couldn't read, and saves nothing over
    /// it. The store is let go then, so the next try opens it again rather than reading through
    /// one that may be what failed.
    private func openSession() async -> AppSession? {
        do {
            #if DEBUG
            if tries < LaunchOptions.failedLaunches {
                throw LaunchOptions.FailedLaunch()
            }
            #endif
            let opened = try store ?? Store.open(.local)
            store = opened
            #if DEBUG
            if resetsStore {
                try await LaunchOptions.resetStore(opened, weightUnit: weightUnit, namer: namer)
                // An earlier launch's, of workouts now gone, which this one won't replace.
                try await ReminderClient.live.replace([])
            }
            #endif
            return try await AppSession(
                opening: opened,
                weightUnit: weightUnit,
                now: now(),
                namer: namer,
                health: HealthSaving(client: healthClient),
                reminders: WorkoutReminders(client: reminderClient),
                calendar: WorkoutCalendar(client: calendarClient),
            )
        } catch is Store.SavedByNewerVersion {
            Logger.app.error("A newer version saved the store: asking for the update")
            isSavedByNewerVersion = true
        } catch {
            Logger.app.fault("Opening nothing: the store didn't open or read: \(error)")
        }
        store = nil
        return nil
    }
}

extension UIApplication {
    /// Whether a sheet, an alert, or a dialog is up over the app, whichever screen showed it.
    fileprivate var isCovered: Bool {
        connectedScenes.compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .contains { $0.rootViewController?.presentedViewController != nil }
    }
}

#Preview {
    @Previewable @State var store = try? Store.open(.inMemory)
    WorkoutLauncher(store: $store, namer: .muscleGroupsOnly, resetsStore: false)
}
