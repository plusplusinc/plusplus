import UIKit

/// iOS holding off the app's suspension while its writes land, or its next Live Activity update
/// does. A class, as the system's Sendable expiry closure reads the task's identifier, known only
/// once it has begun.
final class BackgroundLanding {
    private var task = UIBackgroundTaskIdentifier.invalid

    /// Runs `work`, with iOS asked to hold off suspending the app until it has landed. iOS logs
    /// `name` for one that never does. Canceling the task returned lets iOS go as soon as `work`
    /// returns.
    @discardableResult
    static func land(
        _ name: String,
        _ work: @escaping @MainActor () async -> Void,
    ) -> Task<Void, Never> {
        let landing = BackgroundLanding()
        landing.begin(name)
        return Task {
            await work()
            landing.end()
        }
    }

    private func begin(_ name: String) {
        task = UIApplication.shared.beginBackgroundTask(withName: name) { self.end() }
    }

    /// Ends the task once, whether the work landed or the time ran out first.
    private func end() {
        guard task != .invalid else { return }
        UIApplication.shared.endBackgroundTask(task)
        task = .invalid
    }
}
