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
            let read = try await load()
            guard switches == switchesBefore else { return }
            saved = read
            hasReadSaved = true
            keepSavedInWeekPlan()
        } catch {
            Logger.session.error("The saved workouts didn't load: \(error)")
        }
    }
}
