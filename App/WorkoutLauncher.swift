import DesignSystem
import Health
import OSLog
import Session
import SwiftUI
import WorkoutStore

/// iOS holding off the app's suspension while its writes land. A class, as the system's Sendable
/// expiry closure reads the task's identifier, known only once it has begun.
private final class BackgroundLanding {
    private var task = UIBackgroundTaskIdentifier.invalid

    func begin() {
        task = UIApplication.shared.beginBackgroundTask(withName: "Save edits") { self.end() }
    }

    /// Ends the task once, whether the writes landed or the time ran out first.
    func end() {
        guard task != .invalid else { return }
        UIApplication.shared.endBackgroundTask(task)
        task = .invalid
    }
}

/// Opens where the app launches (`Store.Launch`) before showing it: the workout, so the title
/// never shows New workout and then the saved name, or, after a finish, the Workouts list with
/// its rows already read.
struct WorkoutLauncher: View {
    let store: Store?
    let namer: WorkoutNamer
    let resetsStore: Bool
    let backup: WorkoutBackup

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
    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        if let session {
            // A workout pushed onto the Workouts screen takes the edge swipe back, and one in
            // progress, a finish's hold before its way to Log, or a row's sheet asked for, keeps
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
                switch session.screen {
                case .workout:
                    // A switch to another workout gives a fresh screen: scroll, sheets,
                    // and title.
                    WorkoutScreen(session: session, namer: namer, finishBeats: $finishBeats)
                        .id(session.opened.id)
                case .workouts, .pushedWorkout:
                    WorkoutsScreen(session: session, namer: namer, finishBeats: $finishBeats)
                case .week, .weekWorkout:
                    WeekScreen(session: session, namer: namer, finishBeats: $finishBeats)
                case .log, .workoutSession:
                    LogScreen(session: session)
                }
            }
            // A finish's hold before its trip to Log is still: no touch reaches the screen, its
            // bar, or the drawer until the trip opens the drawer.
            .windowTouchesOff(session.isHeldStill)
            .keepsScreenOn(session.workoutSession != nil)
            // A binding, so a finish redraws only the haptics, not this whole view.
            .finishHaptics($finishBeats)
            // A way through the drawer that the app leaves mid-way lands where it was going,
            // closed. Back at the front, Apple Health gets what it is owed, for saving turned
            // on in the Health app or the system's settings meanwhile, the Watch is asked for
            // what it holds, and what is up in the week is drawn for today, as it is at midnight
            // with the app open.
            // A ruler's value still held saves as the app starts to leave the front: it may not
            // come back. The notification arrives 10 to 20 ms before the scene phase changes
            // (measured on iOS 27.2); both come about 0.3 s after Home is pressed. iOS is asked
            // to hold off suspending the app until every write sent has landed.
            .onReceive(
                NotificationCenter.default
                    .publisher(for: UIApplication.willResignActiveNotification),
            ) { _ in
                session.saveHeld()
                let landing = BackgroundLanding()
                landing.begin()
                Task {
                    await session.landWritesForLeaving()
                    landing.end()
                }
            }
            .onChange(of: scenePhase) { _, phase in
                // Fed every phase, the background included, or it never knows the app left.
                let comesBack = sceneReturn.comesBack(at: phase)
                if phase != .active {
                    session.finishThroughDrawer()
                }
                // Coming to the front or going to the background, not a banner's pause, the
                // backup catches up, after the drawer's finish is sent.
                if phase != .inactive {
                    backup.backUp()
                }
                if phase == .active {
                    session.catchUpHealth()
                    if comesBack {
                        link?.comeForward()
                    }
                    // A rest or count may have moved on while the app was away.
                    activity?.refresh()
                    Task { await session.newDay(weightUnit: WeightUnit(region: locale)) }
                }
            }
            .onReceive(
                NotificationCenter.default
                    .publisher(for: UIApplication.significantTimeChangeNotification),
            ) { _ in Task { await session.newDay(weightUnit: WeightUnit(region: locale)) } }
        } else {
            Color.pp(.background)
                .ignoresSafeArea()
                .task {
                    let launch = await launch()
                    let session = await AppSession(
                        launch: launch,
                        today: now(),
                        weekPlan: weekPlan(),
                        exercises: exercises(),
                        store: store,
                        namer: namer,
                        health: HealthSaving(client: healthClient),
                        backup: backup,
                    )
                    session.now = now
                    // With a plan, the finishes are read before the first frame, so the line
                    // under the workout up shows with it rather than after; the whole log, its
                    // sets with it, only after.
                    if !session.weekPlan.order.isEmpty, !session.weekPlan.trainingDays.isEmpty {
                        await session.refreshFinishes()
                    }
                    // A timed set that ran out while the app was away is logged, before the
                    // screen opens on the workout.
                    session.catchUp()
                    link = PhoneLink(session: session, mirror: .live)
                    activity = WorkoutActivityKeeper(session: session)
                    let weightUnit = WeightUnit(region: locale)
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
                    // Read after the reset a UI test asks for, which empties the receipts too.
                    backup.start()
                }
        }
    }

    private var healthClient: HealthClient {
        #if DEBUG
        LaunchOptions.healthClient ?? .live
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

    /// Read after `launch()`, which may reset the store first. Nil when the read fails, so the
    /// session never saves an empty plan over the stored one.
    private func weekPlan() async -> WeekPlan? {
        guard let store else { return WeekPlan() }
        do {
            return try await store.weekPlan()
        } catch {
            Logger.app.error("No week plan: it didn't load: \(error)")
            return nil
        }
    }

    /// Read after `launch()`, which may reset the store first.
    private func exercises() async -> ExerciseList {
        guard let store else { return .builtIn }
        do {
            return try await store.exercises()
        } catch {
            Logger.app.error("Only the built-in exercises: the created ones didn't load: \(error)")
            return .builtIn
        }
    }

    private func launch() async -> Store.Launch {
        guard let store else { return .newWorkout }
        do {
            #if DEBUG
            if resetsStore {
                try await LaunchOptions.resetStore(
                    store,
                    weightUnit: WeightUnit(region: locale),
                    namer: namer,
                )
            }
            #endif
            return try await store.launch(weightUnit: WeightUnit(region: locale), now: now())
        } catch {
            Logger.app.error("Opening a new workout: the saved one didn't load: \(error)")
            return .newWorkout
        }
    }
}

#Preview {
    WorkoutLauncher(
        store: nil,
        namer: .muscleGroupsOnly,
        resetsStore: false,
        backup: WorkoutBackup(client: .unavailable, store: nil),
    )
}
