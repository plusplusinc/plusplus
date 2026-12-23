import Health

/// What Log shows above its calendar about Apple Health (`AppSession.healthPrompt`), worked out
/// in one place, `HealthSaving.prompt(logHoldsWorkout:)`.
public enum HealthPrompt: Equatable, Sendable {
    case nothing
    /// "Sync to Apple Health", with its ×.
    case offered
    /// In the prompt's place for a moment, or until OK: where syncing can be turned on later.
    case note(Note)

    public enum Note: Equatable, Sendable {
        /// The prompt was dismissed with its ×: Settings can still turn syncing on.
        case dismissed
        /// Apple's sheet, from the prompt, was answered Don't Allow: only the Health app can
        /// turn it on.
        case denied
    }
}

extension HealthSaving {
    /// What Log shows about Apple Health: a note while one shows; else the prompt, once a finish
    /// has made its offer and until its × dismisses it, while the system reads Health as never
    /// asked and Log holds a finished workout, as it asks to sync the workouts there. Once
    /// Apple's sheet is answered, from the prompt or Settings, or with Health unavailable, it
    /// goes with nothing more stored: the access read takes it back.
    func prompt(logHoldsWorkout: Bool) -> HealthPrompt {
        if let note {
            return .note(note)
        }
        guard offer == .offered, access == .notAsked, logHoldsWorkout else { return .nothing }
        return .offered
    }
}
