import DesignSystem
import Health
import OSLog
import Reminders
import Session
import SwiftUI
import WorkoutStore

@main
struct PlusPlusApp: App {
    /// Opened by `WorkoutLauncher`, and held here so a scene made again finds it open; nil until
    /// it opens.
    @State private var store: Store?
    private let namer: WorkoutNamer
    /// Whether to start from an empty store, as the UI tests do.
    private let resetsStore: Bool
    /// The appearance chosen, read here so the first frame shows it.
    @State private var look: Look

    init() {
        #if DEBUG
        namer = LaunchOptions.usesFallbackNames ? .muscleGroupsOnly : .standard
        resetsStore = LaunchOptions.resetsStore
        // A fresh start forgets the appearance and weight unit chosen too, before they are read,
        // the removals Health is owed, the offer of Log's prompt to sync, the reminder, and the
        // calendar, so a UI test's never reach a later launch.
        // A launch argument (`-appearance light`) still answers, from its own domain.
        if resetsStore {
            for key in Look.keys + HealthSaving.keys + WorkoutReminders.keys
                + WorkoutCalendar.keys + [AppWeightUnit.key]
            {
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
        // At launch, before anything else, so a mirrored session the Watch starts is never
        // missed (Apple's `workoutSessionMirroringStartHandler`).
        WorkoutMirror.listen()
        // Before the launch ends too, so the tap on a reminder that launched the app is heard.
        ReminderClient.listen()
    }

    var body: some Scene {
        WindowGroup {
            WorkoutLauncher(store: $store, namer: namer, resetsStore: resetsStore)
                // The window itself is held, so the bars, sheets, alerts, and keyboard follow;
                // nil with Automatic on lets it follow the phone. Void draws only where the
                // scheme is dark (`Color.pp`).
                .preferredColorScheme(look.colorScheme)
                .environment(\.isVoid, look.isVoid)
                .environment(look)
                .modifier(AppWeightUnit())
                .measuresScreenWidth()
                #if DEBUG
                // The public value can't be set; its underscored twin is what it reads.
                .transformEnvironment(\._accessibilityReduceMotion) { reduces in
                    reduces = reduces || LaunchOptions.reducesMotion
                }
                .buildNoteAtLaunch()
                #endif
        }
    }
}

extension Logger {
    static let app = Logger(subsystem: "com.plusplusinc.plusplus", category: "app")
}
