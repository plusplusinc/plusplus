import Foundation
import WorkoutStore

/// Add exercise's open sheet. Its filter is not the sheet's: it is the open workout's
/// (`AppSession.addExerciseFilter`), on again at the next opening until cleared.
public struct AddExerciseSheet: Identifiable {
    /// This opening's own identity, which the picker takes, so every opening starts from fresh
    /// view state (an empty search, the top of the list, no pushed Customize) and none comes up
    /// with the last one's, as a row's sheet did (`RowSheet.opening`).
    public let id = UUID()

    public init() { }
}

/// What a workout is opened to take.
public enum AddAsk: Sendable {
    /// Add exercise, up by itself on this filter.
    case from(ExerciseFilter)
    /// This exercise, at the workout's end.
    case exercise(Exercise)
}

/// An `AddAsk` waiting for its workout's screen to arrive.
struct AddOnShow {
    let ask: AddAsk
    /// The workout as it was put up.
    let workout: Workout
    /// What a new row's weight is in; nil where the ask adds none itself.
    let weightUnit: WeightUnit?
}

extension AppSession {
    /// Opens Add exercise on the open workout's kept filter. The same ask while it is open
    /// changes nothing, so a double tap doesn't build the rising sheet again. Opened by hand, it
    /// takes the place of the opening asked for (`takeAddExerciseOnShow(after:isTouched:)`), and
    /// an exercise already picked goes in first, under it.
    public func openAddExercise() {
        leaveBeforeAddExercise()
        guard addExercise == nil else { return }
        addExercise = AddExerciseSheet()
    }

    /// Asks for `ask` on the workout just put up; nothing without one. After the show, whose reset
    /// would wipe the filter.
    func askToAdd(_ ask: AddAsk?, weightUnit: WeightUnit?) {
        guard let ask else { return }
        if case let .from(filter) = ask {
            addExerciseFilter = filter
        }
        addExerciseOnShow = AddOnShow(ask: ask, workout: current, weightUnit: weightUnit)
    }

    /// What was asked for as the workout showing was put up (`askToAdd(_:weightUnit:)`), once,
    /// `hold` after its screen has finished arriving: Add exercise opens, or the exercise picked
    /// elsewhere is given back, for the screen to add as one picked there.
    ///
    /// The ask is spent however the wait ends. Add exercise doesn't open if the wait is cancelled,
    /// as when the screen goes and its task with it, if the app has left that screen or workout
    /// (`stays(after:)`), if the workout has changed since, if Add exercise was opened by hand
    /// meanwhile, if the drawer, a row's sheet, or an exercise came first, if the screen began to
    /// leave (`leaveBeforeAddExercise()`), or if a finger is down as the wait ends (`isTouched()`):
    /// a press of Back under way pops only as the finger lifts, so until then the screen reads as
    /// staying, and the sheet would rise and come up over the list. An exercise already picked is
    /// added whatever comes.
    @discardableResult
    public func takeAddExerciseOnShow(
        after hold: Duration,
        isTouched: () -> Bool,
    ) async -> Exercise? {
        guard addExerciseOnShow != nil else { return nil }
        let stays = await stays(after: hold)
        guard let asked = addExerciseOnShow else { return nil }
        if stays, case let .exercise(exercise) = asked.ask {
            addExerciseOnShow = nil
            return exercise
        }
        leaveBeforeAddExercise()
        guard stays, !isTouched(), current == asked.workout, rowSheet == nil, !isDrawerOpen,
              !isDrawerHeld else { return nil }
        openAddExercise()
        return nil
    }

    /// Spends the ask the moment the workout screen begins to leave, as UIKit starts a pop, ahead
    /// of the stack's binding (`popWorkout()`), which hears of it after. Add exercise stays down;
    /// an exercise picked goes in at the workout's end unseen.
    public func leaveBeforeAddExercise() {
        guard let asked = addExerciseOnShow else { return }
        addExerciseOnShow = nil
        guard case let .exercise(exercise) = asked.ask, let weightUnit = asked.weightUnit,
              current.id == asked.workout.id else { return }
        var workout = current
        workout.exercises.append(newRow(of: exercise, weightUnit: weightUnit))
        save(workout)
    }

    public func closeAddExercise() {
        addExercise = nil
    }
}
