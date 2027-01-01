import Calendars
import Health
import OSLog
import Reminders
import Session
import SwiftUI
import WorkoutStore

/// The app's launch, once for the process and with no view: opens the store, and, on what it
/// holds, makes the session, the link to the Watch, and the workout's Live Activity. So a workout
/// in progress is the app's, whichever way iOS started it: the Watch starts it in the background,
/// where no one looks. `WorkoutLauncher` opens a scene on the session, once out of there.
@Observable
final class AppLaunch {
    let namer: WorkoutNamer
    private let openStore: () throws -> Store

    /// Whether the store was saved by a newer version of the app: then only `UpdateScreen` shows,
    /// as updating opens it and trying again wouldn't.
    private(set) var isSavedByNewerVersion = false
    /// The link to the Watch, beside the session it follows.
    @ObservationIgnored private(set) var link: PhoneLink?
    /// The workout's Live Activity, beside the session it follows.
    @ObservationIgnored private(set) var activity: WorkoutActivityKeeper?
    /// The try under way, or the one that opened the session; nil before the first, and once one
    /// has failed.
    @ObservationIgnored private var opening: Task<AppSession?, Never>?
    /// Whether the session was made out of the background and no scene shows it yet: the first to
    /// has missed nothing.
    @ObservationIgnored private var isFresh = false
    #if DEBUG
    /// The tries a scene has seen fail, which `-failLaunches` counts.
    @ObservationIgnored private var failuresSeen = 0
    #endif

    init(
        namer: WorkoutNamer,
        openStore: @escaping () throws -> Store = { try .open(.local) },
    ) {
        self.namer = namer
        self.openStore = openStore
    }

    /// The try under way, or the one that opened the session; with neither, one started now.
    @discardableResult
    func start() -> Task<AppSession?, Never> {
        if let opening {
            return opening
        }
        let opening = Task { await open() }
        self.opening = opening
        return opening
    }

    /// The session for a scene opening, caught up with the time since it was made: nil once the
    /// try has failed. A launch that failed before the scene asked, as in the background on a phone
    /// not unlocked since it restarted, is no try the scene saw: it gets one of its own. `isLate`:
    /// the session was made in the background, or for a scene before this one, so the scene also
    /// does what coming back does.
    func openScene() async -> (session: AppSession, isLate: Bool)? {
        guard let session = await start().value else {
            #if DEBUG
            failuresSeen += 1
            #endif
            return nil
        }
        let isLate = !isFresh
        isFresh = false
        if isLate {
            session.catchUp()
        }
        return (session, isLate)
    }

    /// One try: everything the first frame shows is read before it returns the session, and the
    /// rest after.
    private func open() async -> AppSession? {
        let weightUnit = AppWeightUnit.current
        guard let session = await openSession(weightUnit: weightUnit) else {
            opening = nil
            return nil
        }
        session.now = now
        // Read before anything can be added or edited; it is one small row for each exercise ever
        // set.
        await session.readLastNumbers()
        // With a plan, the finishes are read before the first frame, so the line under the workout
        // up shows with it rather than after; the whole log, its sets with it, only after.
        if session.routine.isSet {
            await session.refreshFinishes()
        }
        // A timed set that ran out while the app was away is logged, before the Watch or the Lock
        // Screen hears of the workout. The next set's count begins with it, except in the
        // background, where no one would see it start.
        isFresh = UIApplication.shared.applicationState != .background
        if isFresh {
            session.catchUp()
        } else {
            session.catchUpUnseen()
        }
        link = link(to: session)
        session.followReminderTaps { UIApplication.shared.isCovered }
        activity = WorkoutActivityKeeper(session: session)
        // On the Workouts list, after a finish, the list is read before the first frame, so it
        // never shows empty and then fills. Elsewhere it is read ahead, so the Workouts screen's
        // first showing has its list.
        let showsList = session.screen == .workouts
        if showsList {
            await session.refreshRecent(weightUnit: weightUnit)
        }
        Task {
            if !showsList {
                await session.refreshRecent(weightUnit: weightUnit)
            }
            await session.refreshLog()
            // After the first frame, so HealthKit stays off the way to it: a finish whose save
            // never happened, as with the app closed right after, goes now.
            session.catchUpHealth()
            await session.reminders.refresh()
            session.calendar.refresh()
        }
        return session
    }

    /// Opens the store, and a session on what it holds. Nil when either fails, so the app opens
    /// no workout beside what it couldn't read, and saves nothing over it. The store is let go
    /// then, so the next try opens it again rather than reading through one that may be what
    /// failed.
    private func openSession(weightUnit: WeightUnit) async -> AppSession? {
        do {
            #if DEBUG
            if failuresSeen < LaunchOptions.failedLaunches {
                throw LaunchOptions.FailedLaunch()
            }
            #endif
            let store = try openStore()
            #if DEBUG
            if LaunchOptions.resetsStore {
                try await LaunchOptions.resetStore(store, weightUnit: weightUnit, namer: namer)
                // An earlier launch's, of workouts now gone, which this one won't replace.
                try await ReminderClient.live.replace([])
            }
            #endif
            return try await AppSession(
                opening: store,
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
        return nil
    }

    private func link(to session: AppSession) -> PhoneLink {
        #if DEBUG
        if let watch = LaunchOptions.watch(for: session) {
            return PhoneLink(session: session, mirror: watch.mirror, queue: watch.queue)
        }
        #endif
        return PhoneLink(session: session, mirror: .live, queue: .live)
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
        LaunchOptions.resetsStore ? .unavailable : .live
        #else
        .live
        #endif
    }

    /// The phone's calendars; none for a launch from an empty store, for the same reason.
    private var calendarClient: CalendarClient {
        #if DEBUG
        LaunchOptions.resetsStore ? .unavailable : .live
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
}

/// Starts the launch as the app finishes launching: a launch in the background gets here too, and
/// a process iOS only readies ahead of use (prewarming) never does, so that opens no store.
final class AppDelegate: NSObject, UIApplicationDelegate {
    let launch: AppLaunch = {
        #if DEBUG
        AppLaunch(namer: LaunchOptions.usesFallbackNames ? .muscleGroupsOnly : .standard)
        #else
        AppLaunch(namer: .standard)
        #endif
    }()

    func application(
        _: UIApplication,
        didFinishLaunchingWithOptions _: [UIApplication.LaunchOptionsKey: Any]? = nil,
    ) -> Bool {
        launch.start()
        return true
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
