import DesignSystem
import Health
import OSLog
import Session
import SwiftUI
import WorkoutStore

@main
struct PlusPlusApp: App {
    /// Nil when the store won't open: the app still works, and nothing saves. Better than a
    /// crash at every launch, or a store quietly opened somewhere else. A store a newer version
    /// saved is the one cause told apart, as updating opens it (`isSavedByNewerVersion`).
    private let store: Store?
    /// Whether the store was saved by a newer version of the app: then only `UpdateScreen` shows.
    private let isSavedByNewerVersion: Bool
    private let namer: WorkoutNamer
    /// Whether to start from an empty store, as the UI tests do.
    private let resetsStore: Bool
    /// The appearance chosen, read here so the first frame shows it.
    @State private var look: Look

    init() {
        do {
            store = try Store.open(.local)
            isSavedByNewerVersion = false
        } catch is Store.SavedByNewerVersion {
            Logger.app.error("A newer version saved the store: asking for the update")
            store = nil
            isSavedByNewerVersion = true
        } catch {
            Logger.app.fault("The store didn't open, so nothing will save: \(error)")
            store = nil
            isSavedByNewerVersion = false
        }
        #if DEBUG
        namer = LaunchOptions.usesFallbackNames ? .muscleGroupsOnly : .standard
        resetsStore = LaunchOptions.resetsStore
        // A fresh start forgets the appearance and weight unit chosen too, before they are read,
        // and the removals Health is owed and the offer of Log's prompt to sync, so a UI test's
        // never reach a later launch.
        // A launch argument (`-appearance light`) still answers, from its own domain.
        if resetsStore {
            for key in Look.keys + HealthSaving.keys + [AppWeightUnit.key] {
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
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if isSavedByNewerVersion {
                    UpdateScreen()
                } else {
                    WorkoutLauncher(store: store, namer: namer, resetsStore: resetsStore)
                }
            }
            // The window itself is held, so the bars, sheets, alerts, and keyboard follow;
            // nil with Automatic on lets it follow the phone. Void draws only where the
            // scheme is dark (`Color.pp`).
            .preferredColorScheme(look.colorScheme)
            .environment(\.isVoid, look.isVoid)
            .environment(look)
            .modifier(AppWeightUnit())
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
