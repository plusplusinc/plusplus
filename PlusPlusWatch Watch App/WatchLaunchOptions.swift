import Foundation
import Health
import WorkoutStore

/// Debug launch arguments, read once at launch, so a screenshot shows one fixed state of the
/// boards: `-watchState <WatchFixture>` (or `demo`, `supersetDemo`, or `sectionsDemo`, run live
/// from Start),
/// `-watchPage time|set|list`,
/// `-watchFreeze YES` to hold the clock at the fixture's moment, `-watchDim YES` for wrist
/// down, `-watchName <name>` to show the set page's exercise by another name, for a name's
/// length, and `-watchFigures "10 reps|135 lb/side"` to show its numbers as others, each a
/// number and its unit, for their width; `-watchDimEvery <seconds>` turns the wrist down and up
/// on that beat, for a recording of the change; `-watchHeartRate <bpm>` shows that heart rate,
/// always fresh, and a fixture without it shows no reading (the heart's outline alone), as the
/// simulator gives none; `-watchHeartWait <seconds>` shows the workout waiting for its first
/// reading that long, then that heart rate, or none without one; `-watchPhoneHealth
/// off|notAsked` shows the idle page as with that Health access on the phone. Release builds
/// read none of them.
struct WatchLaunchOptions {
    var state: String?
    var page: String?
    var freeze = false
    var dim = false
    var dimEvery: Double?
    var name: String?
    var figures: [PlanFigure]?
    var heartRate: Double?
    var heartWait: Double?
    var phoneHealth: HealthAccess?

    static let current: Self = {
        #if DEBUG
        let defaults = UserDefaults.standard
        return Self(
            state: defaults.string(forKey: "watchState"),
            page: defaults.string(forKey: "watchPage"),
            freeze: defaults.bool(forKey: "watchFreeze"),
            dim: defaults.bool(forKey: "watchDim"),
            dimEvery: defaults.object(forKey: "watchDimEvery") == nil
                ? nil : defaults.double(forKey: "watchDimEvery"),
            name: defaults.string(forKey: "watchName"),
            figures: defaults.string(forKey: "watchFigures").map { text in
                text.split(separator: "|").map { figure in
                    let parts = figure.split(separator: " ", maxSplits: 1)
                    return PlanFigure(number: String(parts[0]), unit: parts.dropFirst().joined())
                }
            },
            heartRate: defaults.object(forKey: "watchHeartRate") == nil
                ? nil : defaults.double(forKey: "watchHeartRate"),
            heartWait: defaults.object(forKey: "watchHeartWait") == nil
                ? nil : defaults.double(forKey: "watchHeartWait"),
            phoneHealth: defaults.string(forKey: "watchPhoneHealth")
                .flatMap(HealthAccess.init(rawValue:)),
        )
        #else
        return Self()
        #endif
    }()

    #if DEBUG
    /// The fixture named by `-watchState`, if it names one.
    var fixture: WatchFixture? {
        state.flatMap(WatchFixture.init(rawValue:))
    }
    #endif
}
