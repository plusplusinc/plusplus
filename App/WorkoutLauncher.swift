import DesignSystem
import Health
import OSLog
import Session
import SwiftUI
import WorkoutStore

/// Opens where the app launches (`Store.Launch`) before showing it: the workout, so the title
/// never shows New workout and then the saved name, or, after a finish, the Workouts list with
/// its rows already read. A launch that can't read what was saved shows `UnreadScreen` instead.
struct WorkoutLauncher: View {
    let store: Store?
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
    /// The try whose read last failed: while there is one, `UnreadScreen` shows in the workout's
    /// place, and no session is made, so nothing writes, until a read succeeds. Try again starts
    /// a try only once the last has failed, one at a time.
    @State private var failedTry: Int?
    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var scenePhase

    /// Whether the screen after a workout shows: it fades in, where every other change of screen
    /// happens under the drawer, at once.
    private var isFinished: Bool {
        session?.screen == .finished
    }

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
                // One stack, so the screen after a workout can fade in over the workout's.
                ZStack { screen(session) }
                    .animation(isFinished ? .fade : nil, value: isFinished)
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
                BackgroundLanding.land { await session.landWritesForLeaving() }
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
                .overlay {
                    if failedTry != nil {
                        UnreadScreen {
                            guard failedTry == tries else { return }
                            tries += 1
                        }
                    }
                }
                .task(id: tries) {
                    guard let launch = await launch() else {
                        failedTry = tries
                        return
                    }
                    let session = await AppSession(
                        launch: launch,
                        today: now(),
                        weekPlan: weekPlan(),
                        exercises: exercises(),
                        store: store,
                        namer: namer,
                        health: HealthSaving(client: healthClient),
                    )
                    session.now = now
                    // Read before anything can be added or edited; it is one small row for each
                    // exercise ever set.
                    await session.readLastNumbers()
                    // With a plan, the finishes are read before the first frame, so the line
                    // under the workout up shows with it rather than after; the whole log, its
                    // sets with it, only after.
                    if !session.weekPlan.order.isEmpty, !session.weekPlan.trainingDays.isEmpty {
                        await session.refreshFinishes()
                    }
                    // A timed set that ran out while the app was away is logged, before the
                    // screen opens on the workout.
                    session.catchUp()
                    link = PhoneLink(session: session, mirror: .live, queue: .live)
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
        case .week, .weekWorkout:
            WeekScreen(session: session, namer: namer, finishBeats: $finishBeats)
        case .log, .workoutSession:
            LogScreen(session: session)
        case .finished:
            FinishedScreen(session: session)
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

    /// Nil when the read fails, so the app opens no workout beside one in progress it couldn't
    /// read, and saves nothing over it.
    private func launch() async -> Store.Launch? {
        guard let store else { return .newWorkout }
        do {
            #if DEBUG
            if tries < LaunchOptions.failedLaunchReads {
                throw LaunchOptions.FailedRead()
            }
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
            Logger.app.error("Opening nothing: the launch read failed: \(error)")
            return nil
        }
    }
}

#Preview {
    WorkoutLauncher(store: nil, namer: .muscleGroupsOnly, resetsStore: false)
}
