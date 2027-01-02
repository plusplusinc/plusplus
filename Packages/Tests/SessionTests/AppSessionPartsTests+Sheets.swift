import Foundation
import Testing
@testable import Session
@testable import WorkoutRules
@testable import WorkoutStore

/// A sheet open on a workout swapped partway, as the Watch's late log of the exercise before the
/// swap cuts its parts in other places.
extension AppSessionPartsTests {
    /// The Watch's log of `spot` as the exercise its row was first done as, before it heard of a
    /// swap.
    static func late(_ spot: Spot, in session: AppSession) throws -> LinkAction {
        let row = session.current.exercises[spot.row].id
        let set = PlannedSet(row: row, round: spot.round, side: nil)
        let first = try #require(session.workoutSession?.sets.first { $0.row == row })
        var action = LinkAction(seq: 1, at: at(200), action: .log(set))
        action.action.logged = WireLogged(LoggedSet(
            row: row,
            exerciseID: first.exerciseID,
            exerciseName: first.exerciseName,
            round: spot.round,
            side: nil,
            numbers: first.numbers,
            plannedNumbers: first.plannedNumbers,
            loggedAt: at(200),
        ))
        return action
    }

    /// `opening`'s sheet open, on its own or over its row's.
    private static func open(_ opening: SetOpening, over: Bool, in session: AppSession) {
        let row = session.set(of: opening).row
        session.openRowSheet(RowSheet(id: row, set: over ? nil : opening))
        if over {
            session.openSetOver(opening)
        }
    }

    @Test("Each of an exercise's two places reads its comments as its sheet opens")
    func readsComments() async throws {
        for isFirst in [true, false] {
            let session = try session(.swappedBack)
            let done = try #require(session.parts?.shown.workout.exercises.first).id
            session.unlog(PlannedSet(row: done, round: 1, side: nil), at: Self.at(200))
            let places = try #require(session.parts).shown.workout.exercises
                .filter { $0.exercise.id == "push-up" }
            #expect(places.count == 2)
            let place = try #require(isFirst ? places.first : places.last)
            session.openRowSheet(RowSheet(id: place.id))
            #expect(await eventually { session.comments["push-up"] != nil })
        }
    }

    @Test(
        "A set's open sheet stays on its set as a late one moves it to another part",
        arguments: [false, true],
    )
    func keepsItsSet(over: Bool) throws {
        let session = try session(.firstOfSuperset)
        let pull = session.current.exercises[1].id
        session.jump(to: pull, at: Self.at(190))
        let held = try #require(session.parts?.shown.currentSet)
        let opening = session.opening(held, on: .target)
        Self.open(opening, over: over, in: session)

        try session.receiveWhole(Self.late(Spot(0, 2), in: session))
        let now = session.set(of: opening)
        #expect(now != held, "Shown as it was, so nothing is tested")
        #expect(now == session.parts?.shown.currentSet)
        #expect((over ? session.rowSheet?.setOver : session.rowSheet?.set) == opening)
        let four = SetNumbers(target: .reps(4), weight: nil)
        session.change(opening, side: nil, to: four, at: Self.at(210))
        let own = session.workoutSession?.ownNumbers
        #expect(own?.set == PlannedSet(row: pull, round: 2, side: nil))
        #expect(own?.target == .reps(4))
    }

    @Test("An exercise's open sheet closes once late sets used up the last of its own")
    func closesOnAnExerciseGone() throws {
        let session = try session(.firstOfSuperset)
        let incline = session.current.exercises[0].id
        session.openRowSheet(RowSheet(id: incline))

        try session.receiveWhole(Self.late(Spot(0, 2), in: session))
        #expect(session.rowSheet?.id == incline, "It has a set left")
        try session.receiveWhole(Self.late(Spot(0, 3), in: session))
        #expect(session.rowSheet == nil)
    }

    @Test(
        "A set's open sheet closes, and changes nothing more, once its set was another exercise's",
        arguments: [false, true],
    )
    func closesOnASetGone(over: Bool) throws {
        let session = try session(.firstOfSuperset)
        let held = try #require(session.parts?.shown.currentSet)
        let opening = session.opening(held, on: .target)
        Self.open(opening, over: over, in: session)

        try session.receiveWhole(Self.late(Spot(0, 2), in: session))
        #expect(session.rowSheet?.set == nil && session.rowSheet?.setOver == nil)
        #expect((session.rowSheet != nil) == over, "The exercise's own sheet stays")
        let before = session.workoutSession
        let four = SetNumbers(target: .reps(4), weight: nil)
        session.change(opening, side: nil, to: four, at: Self.at(210))
        #expect(session.workoutSession == before)
    }
}
