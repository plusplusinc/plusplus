import DesignSystem
import Health
import OSLog
import Session
import SwiftUI
import WorkoutStore

@main
struct PlusPlusApp: App {
    /// Nil when the store won't open: the app still works, and nothing saves. Better than a
    /// crash at every launch, or a store quietly opened somewhere else.
    private let store: Store?
    private let namer: WorkoutNamer
    /// Whether to start from an empty store, as the UI tests do.
    private let resetsStore: Bool
    /// The appearance chosen, read here so the first frame shows it.
    @State private var look: Look
    /// Backing workouts up, here and not in the session, so a launch with no window could run
    /// one. No build has a server yet, so it is unavailable and nothing leaves the phone.
    @State private var backup: WorkoutBackup

    init() {
        do {
            store = try Store.open(.local)
        } catch {
            Logger.app.fault("The store didn't open, so nothing will save: \(error)")
            store = nil
        }
        #if DEBUG
        namer = LaunchOptions.usesFallbackNames ? .muscleGroupsOnly : .standard
        resetsStore = LaunchOptions.resetsStore
        // A fresh start forgets the appearance chosen too, before it is read, and the removals
        // Health is owed and the offer of Log's prompt to sync, so a UI test's never reach a later
        // launch.
        // A launch argument (`-appearance light`) still answers, from its own domain.
        if resetsStore {
            for key in Look.keys + HealthSaving.keys + WorkoutBackup.keys {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
        if LaunchOptions.turnsOffUIKitAnimations {
            UIView.setAnimationsEnabled(false)
        }
        LiveWorkout.overrideRests(with: LaunchOptions.restOverride)
        #else
        namer = .standard
        resetsStore = false
        #endif
        _look = State(initialValue: Look())
        _backup = State(initialValue: WorkoutBackup(client: .unavailable, store: store))
        // At launch, before anything else, so a mirrored session the Watch starts is never
        // missed (Apple's `workoutSessionMirroringStartHandler`).
        WorkoutMirror.listen()
    }

    var body: some Scene {
        WindowGroup {
            WorkoutLauncher(
                store: store,
                namer: namer,
                resetsStore: resetsStore,
                backup: backup,
            )
            // The window itself is held, so the bars, sheets, alerts, and keyboard follow;
            // nil with Automatic on lets it follow the phone. Void draws only where the
            // scheme is dark (`Color.pp`).
            .preferredColorScheme(look.colorScheme)
            .environment(\.isVoid, look.isVoid)
            .environment(look)
            #if DEBUG
            // The public value can't be set; its underscored twin is what it reads.
            .transformEnvironment(\._accessibilityReduceMotion) { reduces in
                reduces = reduces || LaunchOptions.reducesMotion
            }
            #endif
        }
    }
}

extension Logger {
    static let app = Logger(subsystem: "com.plusplusinc.plusplus", category: "app")
}
