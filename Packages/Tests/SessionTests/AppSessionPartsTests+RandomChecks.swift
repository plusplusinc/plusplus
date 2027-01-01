import Foundation
import Testing
@testable import Session
@testable import WorkoutRules
@testable import WorkoutStore

/// What holds after every tap of `randomTaps()`, and once its workout is finished.
extension AppSessionPartsTests {
    static func kept(in session: AppSession) -> [Kept] {
        (session.workoutSession?.sets ?? []).map(Kept.init)
    }

    static func check(_ session: AppSession, _ tap: String) throws {
        guard let live = session.live, let parts = session.parts else { return }
        let (own, shown) = (live.workoutSession.sets, parts.shown.workoutSession.sets)
        // Each set stored once: a round whole, or a side of it, never both or twice.
        for (set, logged) in Dictionary(grouping: own, by: \.planned.wholeSet) {
            let sides = logged.map(\.side)
            #expect(
                sides == [nil] || Set(sides).count == sides.count && !sides.contains(nil),
                "\(tap): round \(set.round) is stored twice",
            )
        }
        #expect(shown.map(\.id) == own.map(\.id), "\(tap): the sets shown are not those stored")
        for (set, drawn) in zip(own, shown) {
            #expect(parts.planned(drawn.planned) == set.planned, "\(tap): a shown set is another's")
            #expect(parts.shown(set.planned) == drawn.planned, "\(tap): a set is shown elsewhere")
            checkName(of: set, shownAs: drawn, on: parts.shown.workout.exercises, in: live, tap)
        }
        // So a set's sheet steps it as its row's exercise.
        for row in parts.shown.workout.exercises {
            for set in parts.shown.line(of: row.id).compactMap(\.set) {
                let logged = shown.filter { $0.planned.wholeSet == set.wholeSet }
                #expect(
                    logged.allSatisfy { $0.exerciseID == row.exercise.id },
                    "\(tap): \(row.exercise.name) \(set.round) opens another exercise's set",
                )
            }
        }
        // By round: a part done a side at a time has sides where its row, swapped since, has none.
        let rounds = { (sets: [PlannedSet]) in
            sets.map(\.wholeSet).reduce(into: [PlannedSet]()) { rounds, set in
                if rounds.last != set {
                    rounds.append(set)
                }
            }
        }
        #expect(
            rounds(parts.shown.workout.setOrder.map(parts.planned))
                == rounds(live.workout.setOrder),
            "\(tap): the sets shown are not the workout's, in its order",
        )
        #expect(
            parts.shown.currentSet.map(parts.planned) == live.currentSet,
            "\(tap): the set up is not the workout's",
        )
        #expect(parts.shown.setsTally == live.setsTally, "\(tap): the sets done and left differ")
    }

    /// `set` shows under the exercise it was done as on `rows`, those shown, but for one past its
    /// row's sets, lowered since, and one whose row is gone, which no row shows.
    private static func checkName(
        of set: LoggedSet,
        shownAs drawn: LoggedSet,
        on rows: [WorkoutExercise],
        in live: LiveWorkout,
        _ tap: String,
    ) {
        guard let row = rows.first(where: { $0.id == drawn.row }) else {
            #expect(
                !live.workout.exercises.contains { $0.id == set.row },
                "\(tap): a set's row is not shown",
            )
            return
        }
        if drawn.round <= row.plan.sets {
            #expect(
                row.exercise.id == set.exerciseID,
                "\(tap): \(set.exerciseName ?? "") \(set.round) shows under \(row.exercise.name)",
            )
        }
    }

    /// Finished, Log has every set once under the exercise it was done as; started again, the
    /// workout is whole.
    static func finishAndStartAgain(_ session: AppSession, at now: Date, _ seed: String) throws {
        let before = kept(in: session)
        guard session.workoutSession != nil else { return }
        session.finish(at: now)
        let finished = try #require(session.finished?.workoutSession, "\(seed): not finished")
        // A timed set counting at the finish is logged with it.
        #expect(
            Array(finished.sets.map(Kept.init).prefix(before.count)) == before,
            "\(seed): the finish changed a set",
        )
        #expect(finished.sets.count <= before.count + 1, "\(seed): the finish logged two sets")
        let log = finished.loggedExercises(in: .builtIn)
        #expect(Set(log.map(\.id)).count == log.count, "\(seed): an exercise is in Log twice")
        for exercise in log {
            let sets = exercise.rounds.flatMap(\.sides)
            #expect(
                sets.allSatisfy { $0.exerciseID == exercise.id },
                "\(seed): Log has a set under another exercise",
            )
        }
        let listed = log.flatMap(\.rounds).flatMap(\.sides).map(\.id.uuidString).sorted()
        #expect(
            listed == finished.sets.map(\.id.uuidString).sorted(),
            "\(seed): Log has not each set once",
        )

        let again = AppSession(workout: session.current, store: nil, namer: .muscleGroupsOnly)
        again.start(on: session.current.id, at: now.addingTimeInterval(86400))
        let parts = try #require(again.parts, "\(seed): not started again")
        #expect(!parts.isSplit, "\(seed): started again, it is still in parts")
        #expect(parts.shown.workout == session.current, "\(seed): started again, a row is cut")
    }
}
