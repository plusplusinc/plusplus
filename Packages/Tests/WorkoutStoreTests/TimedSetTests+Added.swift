import Foundation
import Testing
@testable import WorkoutStore

/// A count's +15 s through the other device's start and a log, and the rest after a count that
/// ran out.
extension TimedSetTests {
    /// A count begun by Skip rest starts partway through a second of the workout's clock.
    @Test("A count begun partway through a second, run out, rests from its own end")
    func restFromCountsEnd() throws {
        var live = try Self.started(Self.workout(rest: 60))
        live.workoutSession.count?.startClock = 10.6
        let after = try #require(live.handling(.timePassed, at: Self.at(45)))
        #expect(after.rest()?.startClock == 40.6)
    }

    @Test("An earlier start heard from the other device keeps the +15 s tapped here")
    func adoptingKeepsAdded() throws {
        let extended = try Self.extended()
        let set = try #require(extended.currentSet)
        let heard = SetCount(set: set, startClock: 9)
        let after = try #require(extended.applying(.beginCount(heard), at: Self.at(21)))
        #expect(after.count == SetCount(set: set, startClock: 9, added: 15))
    }

    /// An edit while the screen is on its way leaves the count of the set it moved off.
    @Test("A start heard for another set leaves behind the +15 s tapped on the one held")
    func adoptingAnotherSetDropsAdded() throws {
        let extended = try Self.extended()
        var edited = extended.workout
        edited.exercises.swapAt(0, 1)
        let moved = try #require(extended.handling(
            .edited(edited, isOnTheWay: true),
            at: Self.at(21),
        ))
        let next = try #require(moved.currentSet)
        #expect(moved.workoutSession.count?.set == extended.currentSet, "The old count is held")
        let heard = SetCount(set: next, startClock: 25)
        let after = try #require(moved.applying(.beginCount(heard), at: Self.at(22)))
        #expect(after.count == heard)
    }

    @Test("A set logged after +15 s keeps its longer length, and the seconds it had left")
    func loggedCountKeepsAdded() throws {
        let extended = try Self.extended()
        let set = try #require(extended.currentSet)
        let after = try Self.logged(extended, at: 45)
        #expect(after.loggedCount(of: set) == LoggedCount(length: 45, done: 35))
        #expect(after.loggedCount(of: set)?.left == 10)
    }

    /// The timed set started, with +15 s tapped 20 s in.
    private static func extended() throws -> LiveWorkout {
        let live = try started(workout())
        return LiveWorkout(
            workout: live.workout,
            workoutSession: live.extendingCount(by: 15, at: at(20)),
        )
    }
}
