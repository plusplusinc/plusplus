import UIKit

/// iOS holding off the app's suspension while its writes land. A class, as the system's Sendable
/// expiry closure reads the task's identifier, known only once it has begun.
final class BackgroundLanding {
    private var task = UIBackgroundTaskIdentifier.invalid

    /// Runs `writes`, with iOS asked to hold off suspending the app until they have landed. iOS
    /// logs `name` for one that never does.
    static func land(_ name: String, _ writes: @escaping @MainActor () async -> Void) {
        let landing = BackgroundLanding()
        landing.begin(name)
        Task {
            await writes()
            landing.end()
        }
    }

    private func begin(_ name: String) {
        task = UIApplication.shared.beginBackgroundTask(withName: name) { self.end() }
    }

    /// Ends the task once, whether the writes landed or the time ran out first.
    private func end() {
        guard task != .invalid else { return }
        UIApplication.shared.endBackgroundTask(task)
        task = .invalid
    }
}
