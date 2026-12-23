#if DEBUG
import Foundation

extension LaunchOptions {
    /// A launch read failed on purpose (`failedLaunchReads`).
    struct FailedRead: Error { }

    /// `-failLaunchReads <n>`: the launch read and Try again's first `n - 1` fail, as a store
    /// that opened but can't be read, so a test sees the workout in progress kept through them
    /// and Try again reading again.
    static var failedLaunchReads: Int {
        UserDefaults.standard.integer(forKey: "failLaunchReads")
    }
}
#endif
