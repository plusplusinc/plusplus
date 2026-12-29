import WorkoutStore

extension AppSession {
    /// Where the app is, under the drawer.
    public enum Screen: Equatable {
        /// The open workout, at the root, as launched.
        case workout
        /// The Workouts screen, its list showing.
        case workouts
        /// The open workout, pushed onto the Workouts screen from its list.
        case pushedWorkout
        /// Routine: the days you train and the order of the workouts.
        case routine
        /// The open workout, pushed onto Routine from its order, or made from its Add workout.
        case routineWorkout
        /// Log, its list showing.
        case log
        /// A finished workout session, pushed onto Log from its list.
        case workoutSession(WorkoutSession.ID)
        /// The open workout, pushed onto a finished workout session in Log from its next day.
        case loggedWorkout(WorkoutSession.ID)
        /// The workout just finished, on the workout's own screen where that was
        /// (`workoutScreen`), until Done goes on to Log.
        case finished

        /// Whether something is pushed, so the edge swipe goes back rather than opening the
        /// drawer.
        public var isPushed: Bool {
            switch self {
            case .pushedWorkout, .routineWorkout, .workoutSession, .loggedWorkout: true
            case .workout, .workouts, .routine, .log, .finished: false
            }
        }
    }

    /// The screen as it is under a finished workout: finishing changes the workout's screen where
    /// it is, so what it was pushed onto stays, and so does the push.
    public var workoutScreen: Screen {
        screen == .finished ? finishedOn : screen
    }

    /// While a workout is in progress, and through a trip's lead, as a finish's before its workout
    /// shows finished (`isHeldStill`), the drawer stays shut: neither ++ nor a swipe opens it, only
    /// the trip. So it does over a workout just finished, which Done leaves, by a trip to Log, and
    /// its day's menu, by turning back into the workout; and over one opened from the workout's
    /// Logs, where the edge swipe goes back (`logInPlace`).
    public var isDrawerLocked: Bool {
        isInProgress || isHeldStill || (screen == .finished || logInPlace != nil) && trip == nil
    }

    /// Through a trip's lead, as a finish's "++" and the rest after it, the screen holds still:
    /// no touch reaches the app and the drawer is locked, until the trip opens
    /// the drawer or whatever ends it ends the lead (`DrawerTrip`). Observed, and told of a
    /// change only as a lead starts or ends (`trip`).
    public var isHeldStill: Bool {
        access(keyPath: \.isHeldStill)
        return trip?.step == .lead
    }

    /// Shows the Workouts screen and closes the drawer. A finish's trip to Log that this cuts
    /// short leaves no workout for Log to bring in (`endTrip(showing:)`).
    public func showWorkouts() {
        endTrip(showing: .workouts)
        screen = .workouts
        closeDrawer()
    }

    /// Shows `place` by way of the drawer, so the eye sees where it went. From a closed drawer,
    /// as Log's Go to Workouts and Done after a workout go, the drawer first opens with its own
    /// motion, marking the place showing, and is held open longer: the mark waits until the slide
    /// has visibly arrived plus a hold (`opening.arrival` + `opening.holdBefore`), and stays on
    /// `place` for `opening.holdAfter` more once it has landed. From an open one, as a drawer
    /// row is tapped, the mark sets off at once. The mark moves to `place` (`drawerMark`); once
    /// `markWait` has passed, the caller's wait for the mark to land and rest there, plus any
    /// hold, the place swaps and the drawer closes over it. Each beat sleeps to a deadline from
    /// the start.
    ///
    /// One plays at a time; another asked for meanwhile is ignored. Anything that closes the
    /// drawer mid-trip, a tap beside it or a swipe, ends it on `place` (`closeDrawer()`). Where
    /// the drawer is kept shut it goes straight there.
    ///
    /// With a `lead` the trip waits that long before the drawer opens, `place` pending from the
    /// call, so whatever ends a trip ends the wait too. Through the lead the screen holds still
    /// (`isHeldStill`), so only the trip opens the drawer.
    ///
    /// The lead, the opening, the mark, and the close are one task on `beatClock`, the trip's
    /// step moving on with it (`DrawerTrip`). A trip to Log leaves a finish's workout waiting for
    /// it (`justFinished`); one anywhere else leaves none.
    public func show(
        _ place: Showing,
        after lead: Duration = .zero,
        throughDrawer opening: DrawerOpening,
        markWait: Duration,
    ) {
        guard trip == nil else { return }
        // Here, since the trip's own opening keeps its mark (`startShowingDrawer()`): a mark a
        // trip before left goes, so the drawer opens marking what shows.
        if !isDrawerOpen {
            drawerMark = nil
        }
        if place != .log {
            justFinished = nil
        }
        let hasLead = lead > .zero
        trip = DrawerTrip(place: place, step: hasLead ? .lead : .drawer)
        let timing = TripTiming(opening: opening, markWait: markWait)
        var opened: TripBeats?
        if !hasLead {
            // At once, in the caller's turn, as a drawer row's tap moves the mark.
            opened = openTripDrawer(timing)
            guard opened != nil else { return }
        }
        trip?.beats = play(to: place, on: beatClock, after: lead, opened: opened, timing: timing)
    }

    /// The trip's beats, each a sleep to a deadline on `clock`: the lead and the drawer's
    /// opening, if it has yet to open (`opened` nil); then, from the opening, the mark moves to
    /// `place`, and the drawer closes over it.
    private func play(
        to place: Showing,
        on clock: some Clock<Duration>,
        after lead: Duration,
        opened: TripBeats?,
        timing: TripTiming,
    ) -> Task<Void, Never> {
        let now = clock.now
        return Task { [weak self] in
            do {
                var start = now
                var beats = opened
                if beats == nil {
                    try await clock.sleep(until: now.advanced(by: lead), tolerance: .zero)
                    try Task.checkCancellation()
                    start = clock.now
                    beats = self?.openTripDrawer(timing)
                }
                // Kept shut, the trip has landed.
                guard let beats else { return }
                try await clock.sleep(until: start.advanced(by: beats.markAt), tolerance: .zero)
                try Task.checkCancellation()
                self?.drawerMark = place
                try await clock.sleep(until: start.advanced(by: beats.closeAt), tolerance: .zero)
                try Task.checkCancellation()
                self?.closeDrawer()
            } catch {
                // Cancelled: what ended the trip has put the app where it goes.
            }
        }
    }

    /// The trip's drawer, once any lead is over: the step moves on, and the drawer opens if it
    /// is shut, so the mark waits for its slide and holds. Nil where the drawer is kept shut, as
    /// under a row's sheet: the trip has landed, closed.
    private func openTripDrawer(_ timing: TripTiming) -> TripBeats? {
        trip?.step = .drawer
        // From an open drawer the mark moves on the beats' first turn, as from a closed one,
        // so both starts take one path.
        guard !isDrawerOpen else { return TripBeats(markAt: .zero, closeAt: timing.markWait) }
        openDrawer()
        guard isDrawerOpen else {
            closeDrawer()
            return nil
        }
        let opening = timing.opening
        let markAt = opening.arrival + opening.holdBefore
        return TripBeats(markAt: markAt, closeAt: markAt + timing.markWait + opening.holdAfter)
    }

    /// Ends a trip through the drawer that hasn't finished, its lead included, as the app leaves
    /// the foreground: it lands where it was going with the drawer closed. Does nothing when none
    /// is under way.
    public func finishThroughDrawer() {
        guard trip != nil else { return }
        closeDrawer()
    }

    /// A drawer starting to show marks what shows now, not where a finished trip went.
    func startShowingDrawer() {
        if !isDrawerOpen, trip == nil {
            drawerMark = nil
        }
    }

    /// Stops the trip under way, leaving the drawer to the caller, and the mark where it got to
    /// until the drawer next starts to show, as the app goes to show `place`. A finish's workout
    /// waits for Log only where that is Log: left for a Log shown days later, it was left out of
    /// the list, then brought in.
    func endTrip(showing place: Showing) {
        trip?.beats?.cancel()
        trip = nil
        if place != .log, place != .finished {
            justFinished = nil
        }
    }

    /// Puts `place` under the drawer: a workout is no place the drawer goes, so it changes
    /// nothing.
    func land(on place: Showing) {
        switch place {
        case .workouts: screen = .workouts
        case .routine: screen = .routine
        case .log: screen = .log
        case .finished:
            if screen != .finished {
                finishedOn = switch screen {
                case .pushedWorkout, .routineWorkout, .loggedWorkout: screen
                default: .workout
                }
            }
            screen = .finished
        case .workout: break
        }
    }

    /// Pops the workout pushed onto the Workouts screen, Routine, or a workout session in Log,
    /// showing that screen again, as its back button and back swipe do. A push goes through `open`,
    /// `editWorkout`, `startNew`, or `startNewInRoutine`. Add exercise goes with the workout, and
    /// so does New's ask to open it: a
    /// sheet set as a back swipe ends, with nothing left to show it, would otherwise come up over
    /// the next workout shown. Refused while a workout is in progress, which nothing leaves until
    /// it ends. Through a trip, the pop goes ahead, and the trip still lands on its place; through
    /// its lead no touch reaches the app to ask (`isHeldStill`). A workout left empty on Routine
    /// leaves its order (`leaveRoutineIfEmpty()`).
    public func popWorkout() {
        guard workoutSession == nil else { return }
        switch screen {
        case .pushedWorkout: screen = .workouts
        case .routineWorkout:
            screen = .routine
            leaveRoutineIfEmpty()
        case let .loggedWorkout(id): screen = .workoutSession(id)
        default: return
        }
        opensAddExerciseOnShow = nil
        addExercise = nil
    }

    /// Pushes a new, empty workout onto the Workouts screen; an empty one open already is shown
    /// as it is. Nothing is saved for the new workout until it changes. Either way Add exercise
    /// starts with no filter: to the person, New is a different workout.
    public func startNew() async {
        await startNew(named: "", pushing: .pushedWorkout)
    }

    /// `startNew()`, on `pushed`, for a workout with a `name`, typed in a search: that one is
    /// always made, and saved at once, as an exercise made from a search is. False when another
    /// switch took the tap.
    @discardableResult
    func startNew(named name: String, pushing pushed: Screen) async -> Bool {
        guard !isSwitching else { return false }
        addExerciseFilter = ExerciseFilter()
        guard !(name.isEmpty && current.holdsNothing) else {
            show(current, on: pushed)
            return true
        }
        let made = Workout(name: name)
        await switchTo(pushing: pushed) { made }
        guard current.id == made.id else { return false }
        if !name.isEmpty {
            save(current)
        }
        return true
    }

    /// New from the Workouts list's Create row, shown while any of its filters is on or a search
    /// is typed: `startNew()`, with the `name` typed, if any, then Add exercise starts on the
    /// list's Muscle and Equipment filters, its Length carrying nothing, and comes up by itself
    /// once the workout screen has arrived and the new workout has rested
    /// (`takeAddExerciseOnShow(after:isTouched:)`), with no filter if none carried.
    public func startNew(from listFilter: WorkoutFilter, named name: String = "") async {
        guard await startNew(named: name, pushing: .pushedWorkout) else { return }
        // After the show, whose reset on a new workout's id would wipe it.
        addExerciseFilter = listFilter.carried
        opensAddExerciseOnShow = current
    }

    /// The list a screen a workout is pushed onto draws, Workouts or Routine: `held`, the
    /// list as the push left it, while something is pushed, so an edit to the workout redraws
    /// nothing hidden; the list as it is now once nothing is, whatever popped it.
    public func listed(heldWhilePushed held: [Workout]?) -> [Workout] {
        if workoutScreen.isPushed, let held { held } else { listed }
    }

    /// The place showing: the Workouts screen, Log, or a workout, which the drawer marks as
    /// Workouts while its row still goes to the list.
    public var showing: Showing {
        switch screen {
        case .workouts: .workouts
        case .routine: .routine
        case .log, .workoutSession: .log
        case .workout, .pushedWorkout, .routineWorkout, .loggedWorkout: .workout
        case .finished: .finished
        }
    }

    /// The beats of a drawer opened for a trip through it
    /// (`show(_:after:throughDrawer:markWait:)`):
    /// when its slide has visibly arrived, and how long it is held open before the mark moves
    /// and after it lands.
    public struct DrawerOpening: Sendable {
        let arrival: Duration
        let holdBefore: Duration
        let holdAfter: Duration

        public init(arrival: Duration, holdBefore: Duration, holdAfter: Duration) {
            self.arrival = arrival
            self.holdBefore = holdBefore
            self.holdAfter = holdAfter
        }
    }

    public enum Showing {
        case workouts
        case routine
        case log
        case workout
        /// A workout just finished, which the drawer marks as it does a workout.
        case finished
    }

    /// Whether the open workout has anything to delete, for the workout screen's Delete: one
    /// with nothing saved has none, and one in progress is not deleted (`delete(_:)`).
    public var canDeleteOpen: Bool {
        !current.holdsNothing && workoutSession == nil
    }
}

/// A trip's beats as `show(_:after:throughDrawer:markWait:)` was asked for them.
private struct TripTiming {
    let opening: AppSession.DrawerOpening
    let markWait: Duration
}

/// When a trip's mark moves and its drawer closes, from the drawer's opening.
private struct TripBeats {
    let markAt: Duration
    let closeAt: Duration
}
