import OSLog
import WorkoutStore

/// The switch to another workout.
extension AppSession {
    /// Pushes a saved workout onto the Workouts screen, or onto Routine from its order, where back
    /// returns, or, from `.workout`, at the root, as a launch does; marked opened, so a relaunch
    /// opens it. Opened from a `subroutine`, its card or its reminder, it says that one's turn and
    /// counts for it (`openedFrom`). The open one shows as it is now, edits included, and is marked
    /// opened too: after a finish it is still the one held. One the store can't read, as with the
    /// phone's storage full, opens as it is listed.
    public func open(
        _ id: Workout.ID,
        weightUnit: WeightUnit,
        from place: Showing = .workouts,
        in subroutine: Subroutine.ID? = nil,
    ) async {
        let pushed: Screen = switch place {
        case .routine: .routineWorkout
        case .workout: .workout
        case .workouts, .log: .pushedWorkout
        }
        await open(id, weightUnit: weightUnit, on: pushed, in: subroutine)
    }

    /// `open(_:weightUnit:from:in:)`, on `pushed`.
    func open(
        _ id: Workout.ID,
        weightUnit: WeightUnit,
        on pushed: Screen,
        in subroutine: Subroutine.ID? = nil,
    ) async {
        guard !isSwitching else { return }
        guard id != current.id else {
            show(current, on: pushed, in: subroutine)
            await markOpened(id)
            return
        }
        guard let store else { return }
        await switchTo(pushing: pushed, in: subroutine) {
            await markOpened(id)
            let read: Workout?
            do {
                read = try await writes.reading {
                    try await store.workout(id, weightUnit: weightUnit)
                }
            } catch {
                Logger.session.error("The workout didn't load: \(error)")
                read = saved.first { $0.id == id }
            }
            return withUnstored([read].compactMap(\.self)).first { $0.id == id }
        }
    }

    private func markOpened(_ id: Workout.ID) async {
        await writes.land(.save(.opened) { try await $0.openWorkout(id, at: .now) })
    }

    /// Lets the last edit land, then pushes the workout `next` gives, if any. An edit made while
    /// `next` runs lands before the next workout shows, too. A switch already under way takes
    /// the tap. Internal so a test can hold `next`.
    func switchTo(
        pushing pushed: Screen = .pushedWorkout,
        in subroutine: Subroutine.ID? = nil,
        _ next: () async -> Workout?,
    ) async {
        guard !isSwitching else { return }
        isSwitching = true
        defer { isSwitching = false }
        await finishSaving()
        let workout = await next()
        await finishSaving()
        if let workout {
            show(workout, on: pushed, in: subroutine)
        }
    }

    func show(
        _ workout: Workout,
        on shown: Screen = .pushedWorkout,
        in subroutine: Subroutine.ID? = nil,
    ) {
        // The workout left stays in the list at its place, before its last save reads back.
        saved = saved.withOpen(current)
        // A workout put up during a trip ends it, or its late close would land over the workout.
        endTrip(showing: .workout)
        switches += 1
        launchPick = nil
        openedFrom = subroutine
        if workout.id != current.id {
            addExerciseFilter = ExerciseFilter()
        }
        opensAddExerciseOnShow = nil
        // Add exercise goes with the workout it was opened on, as at `popWorkout()`.
        addExercise = nil
        current = workout
        screen = shown
    }
}
