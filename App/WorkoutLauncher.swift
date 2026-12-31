import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// Opens a scene where the app launched (`Store.Launch`), once `AppLaunch` has the session: on the
/// workout, so the title never shows New workout and then the saved name, or, after a finish, on
/// the Workouts list with its rows already read. A launch that can't open the store or read what
/// was saved shows `UnreadScreen` instead, and one whose store a newer version saved,
/// `UpdateScreen`.
struct WorkoutLauncher: View {
    let launch: AppLaunch

    /// The launch's session, once this scene shows it.
    @State private var session: AppSession?
    /// Whether the session was made before this scene could show it (`AppLaunch.openScene()`).
    @State private var isLate = false
    /// A finish's two impacts, held here so they outlive the workout screen.
    @State private var finishBeats = FinishBeats()
    /// Whether the app has been in the background since it was last active, so the Watch is
    /// asked for what it holds as it comes back; and whether this scene has left it yet, which
    /// opening the session waits for.
    @State private var sceneReturn = SceneReturn()
    /// The launch's tries this scene has asked for: Try again raises it, which runs the launch
    /// again.
    @State private var tries = 0
    /// The try that last failed: while there is one, `UnreadScreen` shows in the workout's place,
    /// and no session is made, so nothing writes, until one succeeds. Try again, or coming back
    /// to the app, starts a try only once the last has failed, one at a time.
    @State private var failedTry: Int?
    @Environment(\.weightUnit) private var weightUnit
    @Environment(\.scenePhase) private var scenePhase

    private var namer: WorkoutNamer { launch.namer }

    var body: some View {
        if let session {
            // A workout pushed onto the Workouts screen takes the edge swipe back, and one in
            // progress, a finish's hold, or a row's sheet asked for, keeps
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
            // A finish's hold is still: no touch reaches the workout's screen, its bar, or the
            // drawer.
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
            // From the phase it opens in where a return is owed, as after a launch in the
            // background: with the scene active by then, no change follows.
            .onChange(of: scenePhase, initial: isLate) { _, phase in
                // Fed every phase, the background included, or it never knows the app left.
                let comesBack = sceneReturn.comesBack(at: phase)
                if phase != .active {
                    session.finishThroughDrawer()
                } else {
                    session.catchUpHealth()
                    if comesBack {
                        launch.link?.comeForward()
                    }
                    // A rest or count may have moved on while the app was away.
                    launch.activity?.refresh()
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
        } else if launch.isSavedByNewerVersion {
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
                .task(id: tryDue) { [tryDue] in
                    guard let tryDue else { return }
                    guard let opened = await launch.openScene() else {
                        failedTry = tryDue
                        return
                    }
                    if opened.isLate {
                        isLate = true
                        sceneReturn.noteBackground()
                    }
                    session = opened.session
                }
        }
    }

    /// The try to ask the launch for: none until out of the background, where a launch builds this
    /// view with no one looking. Opening the session begins the count due, and the workout screen
    /// then runs the workout on. Its task captures it, or the run for none would find the scene out
    /// by then, and ask too.
    private var tryDue: Int? { sceneReturn.hasLeftBackground ? tries : nil }

    /// Runs the launch again, once the last try has failed.
    private func tryAgain() {
        guard failedTry == tries else { return }
        tries += 1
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
        case .log, .workoutSession, .loggedWorkout:
            LogScreen(session: session, namer: namer, finishBeats: $finishBeats)
        }
    }
}

#Preview {
    @Previewable @State var launch = AppLaunch(namer: .muscleGroupsOnly) { try .open(.inMemory) }
    WorkoutLauncher(launch: launch)
}
