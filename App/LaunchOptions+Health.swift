#if DEBUG
import Foundation
import Health
import Session
import Synchronization
import WorkoutStore

extension LaunchOptions {
    /// Apple Health for this launch. `-seedHealth notAsked|on|off` gives a fake that starts
    /// there, whose ask turns it on, for screenshots of Settings in each state; `live`, the
    /// device's own, whatever the store. Otherwise a launch
    /// from an empty store, as the UI tests start, gets none: the simulator's Health permission
    /// outlives a run, and a test would depend on the one before it.
    static var healthClient: HealthClient? {
        if UserDefaults.standard.string(forKey: "seedHealth") == "live" {
            return .live
        }
        let seeded: HealthAccess? = switch UserDefaults.standard.string(forKey: "seedHealth") {
        case "notAsked": .notAsked
        case "on": .on
        case "off": .off
        default: nil
        }
        if let seeded {
            return FakeHealth(seeded).client
        }
        return resetsStore ? .unavailable : nil
    }

    /// `-seedHealthHeartRate YES`, with `-seedLog YES -seedHealth live`: puts a heart rate in the
    /// simulator's Health for every other workout of the log, asking to write it first.
    /// `-seedWatchHeartRate YES`: as if the Watch app had sent this phone a heart rate before.
    static func seedHealth(_ log: [WorkoutSession]) async throws {
        if UserDefaults.standard.bool(forKey: "seedWatchHeartRate") {
            UserDefaults.standard.set(true, forKey: HealthSaving.watchHeartRateKey)
        }
        guard UserDefaults.standard.bool(forKey: "seedHealthHeartRate") else { return }
        try await HealthClient.seed(
            log.enumerated().filter { $0.offset.isMultiple(of: 2) }
                .flatMap { heartRates(of: $0.element) },
        )
    }
}

/// A Health that answers as seeded and removes and saves nothing, handing back a new id for each
/// save.
private final class FakeHealth: Sendable {
    private let access: Mutex<HealthAccess>

    init(_ access: HealthAccess) {
        self.access = Mutex(access)
    }

    var client: HealthClient {
        HealthClient(
            access: { self.access.withLock { $0 } },
            ask: {
                self.access.withLock { access in
                    if access == .notAsked {
                        access = .on
                    }
                }
            },
            remove: { _ in },
            save: { _ in UUID() },
            asksForHeartRate: { false },
            askForHeartRate: { },
            heartRates: { _ in [] },
            heartRateZones: { [] },
        )
    }
}
#endif
