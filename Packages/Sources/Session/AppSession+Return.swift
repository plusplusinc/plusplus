import Foundation
import OSLog
import WorkoutStore

extension AppSession {
    /// Back in the foreground after `away` seconds out of it. After a short time away
    /// (`Store.longAway`) the app is where it was left. After a long one, with no workout in
    /// progress, no switch under way, and no text being edited, the workout the week plan has
    /// up now shows (`Store.workoutDue`), as a launch would open it: at the root, the drawer and
    /// the workout screen's sheets closed, a workout pushed on Workouts or Week popped first, as
    /// its back button would. With nothing up there is nothing to win, and where it already
    /// shows at the root nothing changes. Then, either way, what reads today is drawn again
    /// (`newDay(weightUnit:calendar:)`), whose swap at a new day stays beside this one.
    public func cameBack(
        after away: TimeInterval,
        isEditingText: () -> Bool,
        weightUnit: WeightUnit,
        calendar: Calendar = .current,
    ) async {
        if away >= Store.longAway, !isEditingText(), workoutSession == nil {
            await showDue(weightUnit: weightUnit, calendar: calendar, isEditingText: isEditingText)
        }
        await newDay(weightUnit: weightUnit, calendar: calendar)
    }

    /// Shows the workout up now, as `cameBack(after:isEditingText:weightUnit:calendar:)` says.
    /// The read runs as a switch, after the last edit has landed, so most taps meanwhile are
    /// refused; one that moved the screen, a sheet, the drawer, or the workout, or text taken up
    /// meanwhile, keeps what it touched.
    private func showDue(
        weightUnit: WeightUnit,
        calendar: Calendar,
        isEditingText: () -> Bool,
    ) async {
        guard let store else { return }
        let before = (screen, current, isDrawerOpen, rowSheet?.id, addExercise?.id)
        var due: Workout?
        await switchTo {
            do {
                due = try await store.workoutDue(
                    weightUnit: weightUnit,
                    now: now(),
                    calendar: calendar,
                )
            } catch {
                Logger.session.error("The workout up didn't load on coming back: \(error)")
            }
            return nil
        }
        guard let due, workoutSession == nil, !isEditingText(),
              before == (screen, current, isDrawerOpen, rowSheet?.id, addExercise?.id),
              screen != .workout || due.id != current.id
        else { return }
        popWorkout()
        show(due.id == current.id ? current : due, on: .workout)
        launchPick = (due.id, now())
        closeDrawer()
        closeRowSheet()
        closeAddExercise()
    }
}
