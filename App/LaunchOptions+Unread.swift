#if DEBUG
import Foundation

extension LaunchOptions {
    /// A launch read failed on purpose (`-failLaunchReads`).
    struct FailedRead: Error { }

    /// The launch reads failed so far, against `-failLaunchReads`.
    private static var failedReads = 0

    /// `-failLaunchReads <n>`: the first `n` launch reads in this run fail, as a store that
    /// opened but can't be read, so a test sees the workout in progress kept through them and
    /// Try again reading again. Counts each read it fails.
    static func failsLaunchRead() -> Bool {
        let failing = UserDefaults.standard.integer(forKey: "failLaunchReads")
        guard failedReads < failing else { return false }
        failedReads += 1
        return true
    }
}
#endif
