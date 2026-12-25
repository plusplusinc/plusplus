#if DEBUG
import Foundation
import OSLog
import Synchronization

/// What kept the app awake with the phone locked, for the trial of `AwakeSession` on a real
/// phone: debug builds only, in the app's log, category "lock-trial", and on the phone in a file
/// too, since collecting a device's log takes an administrator's password and copying a file from
/// the app does not:
///
///     xcrun devicectl device copy from --device <phone> --domain-type appDataContainer \
///         --domain-identifier <bundle id> --source Documents/lock-trial.log --destination .
public enum TrialLog {
    private static let logger = Logger(
        subsystem: "com.plusplusinc.plusplus",
        category: "lock-trial",
    )
    #if os(iOS)
    private static let file = Mutex(URL.documentsDirectory.appending(path: "lock-trial.log"))
    #endif

    /// Whether the phone is locked and the app at the front, set by the app: this layer has no UI.
    @MainActor public static var place: (() -> String)?

    /// A heart rate from the Watch, read `date`, as it reaches the phone: how old it is by then,
    /// and whether the phone was locked. Never the number, as the file goes into backups.
    @MainActor
    public static func noteHeartRate(readAt date: Date) {
        let age = Int(Date.now.timeIntervalSince(date))
        note("A heart rate, read \(age) s ago; \(place?() ?? "no card sent yet")")
    }

    public static func note(_ text: String) {
        logger.notice("\(text, privacy: .public)")
        #if os(iOS)
        let time = Date.now.formatted(.iso8601.time(includingFractionalSeconds: true))
        file.withLock { file in
            do {
                if !FileManager.default.fileExists(atPath: file.path) {
                    try Data().write(to: file)
                }
                let handle = try FileHandle(forWritingTo: file)
                defer { try? handle.close() }
                try handle.seekToEnd()
                try handle.write(contentsOf: Data("\(time)  \(text)\n".utf8))
            } catch {
                logger.error("The trial's file did not take a line: \(error)")
            }
        }
        #endif
    }
}
#endif
