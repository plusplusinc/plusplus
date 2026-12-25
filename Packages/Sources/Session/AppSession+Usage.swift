import WorkoutStore

/// What Log shows under its workouts about usage data (`AppSession.usagePrompt`).
public enum UsagePrompt: Equatable, Sendable {
    case nothing
    /// "Share usage data to help improve PlusPlus?", with its ×.
    case offered
    /// In the ask's place for a moment, or until OK, once shared from it: where to turn it off.
    case thanks
}

/// What the session tells of its use, once the person shares it (`UsageSharing`): the app opened,
/// a workout started, and a workout finished, as Start and Finish make them.
extension AppSession {
    /// The one ask to share usage data, from the first finished workout until it is answered
    /// here or in Settings. Left alone it stays, under more workouts each time.
    public var usagePrompt: UsagePrompt {
        if usage.isThanking {
            return .thanks
        }
        guard usage.isAvailable, usage.answer == nil, log?.workoutSessions.isEmpty == false else {
            return .nothing
        }
        return .offered
    }

    /// The ask's Share: its thanks takes its place.
    public func shareUsageFromPrompt() async {
        await shareUsage()
        if usage.isShared {
            usage.thank()
        }
    }

    /// Shares usage data from here on, beginning with the latest finished workout. With Log not
    /// read, nothing is shared: which workout is the person's first couldn't be told.
    public func shareUsage() async {
        if log == nil {
            await refreshLog()
        }
        guard let log else { return }
        let finishes = log.workoutSessions.compactMap { finished in
            finished.endedAt.map {
                UsageSharing.History.Finish(
                    id: finished.id,
                    startedAt: finished.startedAt,
                    endedAt: $0,
                )
            }
        }
        usage.share(UsageSharing.History(
            count: finishes.count,
            first: finishes.last?.endedAt,
            latest: finishes.first,
        ))
        noteOpened()
    }

    /// The app is open: at launch, once the saved workouts are read, and each time it comes back
    /// to the front. Told once a day, and only if shared.
    public func noteOpened() {
        guard hasReadSaved else { return }
        usage.opened(
            workoutsSaved: listed.count,
            hasRoutine: !weekPlan.order.isEmpty && !weekPlan.trainingDays.isEmpty,
            at: now(),
        )
    }
}
