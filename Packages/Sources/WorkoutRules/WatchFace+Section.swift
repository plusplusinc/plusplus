import Foundation

extension WatchFace {
    /// A section the workout has just moved into, whose name the Watch shows for a moment.
    public struct Opening: Equatable, Sendable {
        /// The section in this time through the workout, so each shows its name once in it, and
        /// again the next time.
        public struct Start: Hashable, Sendable {
            public let workoutSession: UUID
            public let section: WorkoutSection.ID
        }

        public let id: Start
        public let name: String
    }

    /// How long the name shows.
    public static let openingLength = 2.0

    /// How long after a section starts its name may still come up: the time it shows and a
    /// second for the page's next redraw. Past it, as on opening the app or raising the wrist
    /// later, the section has been under way too long to say so.
    static let openingLimit = openingLength + 1
}

extension LiveWorkout {
    /// The section of `row`, the exercise the page is on, while it has only just started; nil
    /// for one without a name, one with a set done, or a paused workout.
    ///
    /// It starts as the workout moves on to it: at the log that leads to it, so its name is up
    /// through the start of the rest before it. The first, and one jumped to, start with their
    /// "Start in", all through it, as the Watch may wake to one some seconds in.
    func opening(on row: WorkoutExercise.ID, at now: Date) -> WatchFace.Opening? {
        guard !workoutSession.isPaused,
              let section = workout.section(of: row), !section.name.isEmpty,
              !workoutSession.sets.contains(where: {
                  (workout.section(of: $0.row) ?? $0.section)?.id == section.id
              }),
              hasJustMovedOn(at: now)
        else { return nil }
        return WatchFace.Opening(
            id: .init(workoutSession: workoutSession.id, section: section.id),
            name: section.name,
        )
    }

    private func hasJustMovedOn(at now: Date) -> Bool {
        let coming: PlannedSet? = switch situation(at: now) {
        case let .comingUp(set): set
        case let .countingIn(count): count.set
        default: nil
        }
        if let coming, workoutSession.sets.isEmpty || workoutSession.jump == coming {
            return true
        }
        guard let moved = workoutSession.sets.last?.clockWhenLogged else { return false }
        return workoutSession.clock(at: now) < moved + WatchFace.openingLimit
    }
}
