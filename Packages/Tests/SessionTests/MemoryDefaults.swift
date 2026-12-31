import Foundation
import Synchronization

/// A device's defaults, held in memory: a relaunch is a second session over the same one.
///
/// Each on-disk domain is a file the system's preferences daemon holds open, and these tests all
/// run at once: a few hundred domains ran it out of files, and it refused writes, so what a
/// session had cleared came back at the test's next launch.
final nonisolated class MemoryDefaults: UserDefaults {
    /// Each value as a property list, which is all that defaults on disk hold.
    private let values = Mutex<[String: Data]>([:])

    init() {
        // Nothing reaches the domain this names: every read and write goes through the three
        // methods below, as the typed ones do.
        super.init(suiteName: "MemoryDefaults")!
    }

    override func object(forKey key: String) -> Any? {
        values.withLock { $0[key] }.flatMap {
            try? PropertyListSerialization.propertyList(from: $0, format: nil)
        }
    }

    override func set(_ value: Any?, forKey key: String) {
        guard let value else { return removeObject(forKey: key) }
        do {
            let data = try PropertyListSerialization.data(
                fromPropertyList: value,
                format: .binary,
                options: 0,
            )
            values.withLock { $0[key] = data }
        } catch {
            preconditionFailure("Not something defaults can hold, for \(key): \(error)")
        }
    }

    override func removeObject(forKey key: String) {
        values.withLock { $0[key] = nil }
    }
}
