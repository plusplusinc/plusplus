import Foundation

extension WorkoutPhase {
    /// The set whose "Log early" key is filling, if one is.
    public var loggedEarly: PlannedSet? {
        guard case let .loggingEarly(set) = self else { return nil }
        return set
    }

    /// "Log early" is tapped on `set`, which `store` logs, in the same turn: whatever then comes
    /// between the tap and its key filling, an edit, the Watch, End, or the app going away, the
    /// log stands. Only on a set that is up; else nothing is stored.
    @discardableResult
    public mutating func logEarly(_ set: PlannedSet, storing store: () -> Void) -> Bool {
        guard takesLog else { return false }
        self = .loggingEarly(set)
        store()
        return true
    }
}
