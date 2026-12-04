import Foundation
import OSLog
import WorkoutStore

extension AppSession {
    /// Back in the foreground after `away` seconds out of it. After a short time away
    /// (`Store.longAway`) the app is where it was left. After a long one, with no workout in
    /// progress, no switch under way, and no text being edited, it shows what a launch would
    /// open now (`Store.launch`), as a launch finds the app: the workout up on the week plan,
    /// at the root, or the Workouts list, the drawer and the workout screen's sheets closed.
    /// Where that already shows, nothing changes. Then, either way, what reads today is drawn
    /// again (`newDay(weightUnit:calendar:)`).
    public func cameBack(
        after away: TimeInterval,
        isEditingText: Bool,
        weightUnit: WeightUnit,
        calendar: Calendar = .current,
    ) async {
        if away >= Store.longAway, !isEditingText, workoutSession == nil {
            await showLaunch(weightUnit: weightUnit, calendar: calendar)
        }
        await newDay(weightUnit: weightUnit, calendar: calendar)
    }

    /// Shows what a launch would open now, as `cameBack(after:isEditingText:weightUnit:calendar:)`
    /// says. The read runs as a switch, after the last edit has landed, so a tap meanwhile is
    /// refused rather than overtaken.
    private func showLaunch(weightUnit: WeightUnit, calendar: Calendar) async {
        guard let store else { return }
        var read: Store.Launch?
        await switchTo {
            do {
                read = try await store.launch(
                    weightUnit: weightUnit,
                    now: now(),
                    calendar: calendar,
                )
            } catch {
                Logger.session.error("What a launch opens didn't load on coming back: \(error)")
            }
            return nil
        }
        guard let read, workoutSession == nil else { return }
        switch read {
        case .inProgress:
            return
        case .workouts:
            guard screen != .workouts else { return }
            showWorkouts()
        case let .workout(workout):
            guard screen != .workout || workout.id != current.id else { return }
            show(workout.id == current.id ? current : workout, on: .workout)
            launchPick = (workout.id, now())
        case .newWorkout:
            guard screen != .workout || !current.isEmpty else { return }
            show(current.isEmpty ? current : Workout(), on: .workout)
        }
        closeDrawer()
        closeRowSheet()
        closeAddExercise()
    }
}
