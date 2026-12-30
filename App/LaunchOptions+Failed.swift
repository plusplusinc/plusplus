#if DEBUG
import Foundation

extension LaunchOptions {
    /// A launch failed on purpose (`failedLaunches`).
    struct FailedLaunch: Error { }

    /// `-failLaunches <n>`: the launch and Try again's first `n - 1` fail before the store opens,
    /// as with the disk full, so a test sees the workout in progress kept through them and Try
    /// again opening the store.
    static var failedLaunches: Int {
        UserDefaults.standard.integer(forKey: "failLaunches")
    }
}
#endif
