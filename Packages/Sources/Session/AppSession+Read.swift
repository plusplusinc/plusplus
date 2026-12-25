import OSLog
import WorkoutStore

extension AppSession {
    /// Reads the saved workouts again, for the Workouts screen and the Customize form's Used in.
    /// A read that fails leaves the last one, to be tried again at the next refresh; one that
    /// started before a switch is dropped, since it may be missing the workout left.
    public func refreshRecent(weightUnit: WeightUnit) async {
        guard let store else { return }
        await refreshRecent { try await store.workoutsByRecency(weightUnit: weightUnit) }
    }

    /// `refreshRecent(weightUnit:)` with the read `load` gives. Internal so a test can hold it.
    func refreshRecent(reading load: () async throws -> [Workout]) async {
        let switchesBefore = switches
        do {
            let read = try await writes.reading(load)
            guard switches == switchesBefore else { return }
            saved = withUnstored(read)
            hasReadSaved = true
            keepSavedInWeekPlan()
        } catch {
            Logger.session.error("The saved workouts didn't load: \(error)")
        }
    }

    /// Workouts `read` from the store, as they are with what it refused so far (`StoreWrites`):
    /// each edited, deleted, and read through the exercises as the session has them.
    func withUnstored(_ read: [Workout]) -> [Workout] {
        writes.waiting.isEmpty ? read : writes.over(read).map { $0.read(as: exercises) }
    }
}

/// What the store has refused and the app would lose if it closed now, for the screens to say so.
extension AppSession {
    /// Whether the store lacks the open workout's last edit, or anything done in it so far.
    public var isOpenWorkoutUnsaved: Bool {
        unsaved.contains(.workout(current.id)) || workoutSession.map { isUnsaved($0.id) } == true
    }

    /// Whether the store lacks workout session `id` as it is now, in progress or finished.
    public func isUnsaved(_ id: WorkoutSession.ID) -> Bool {
        unsaved.contains(.workoutSession(id))
    }
}
