/// The phone's workout sessions the app still answers for: the one that runs for the workout, and
/// those asked to end that iOS hasn't yet said have. One can start late, after its workout has
/// ended and another begun, so whichever starts that isn't the current one is ended.
struct HeldSessions<Session: AnyObject> {
    /// What a session that just began to run is due.
    enum Due {
        case end
        case pause
    }

    private(set) var current: Session?
    /// Held, as one let go of could run on with nothing told of its start.
    private(set) var ending: [Session] = []
    var isPaused = false

    mutating func take(_ session: Session, isPaused: Bool) {
        current = session
        self.isPaused = isPaused
    }

    /// Lets go of the current one, for the caller to end; nil with none.
    mutating func letGo() -> Session? {
        guard let session = current else { return nil }
        ending.append(session)
        current = nil
        return session
    }

    /// What to ask again of `session` now that it runs, as Apple documents a pause and an end only
    /// for one running.
    func due(_ session: Session) -> Due? {
        guard current === session else { return .end }
        return isPaused ? .pause : nil
    }

    /// `gone` ended or failed; true where it was the current one.
    mutating func lost(_ gone: Session) -> Bool {
        ending.removeAll { $0 === gone }
        guard current === gone else { return false }
        current = nil
        return true
    }
}
