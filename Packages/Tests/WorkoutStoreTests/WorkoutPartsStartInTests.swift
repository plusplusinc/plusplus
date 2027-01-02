import Foundation
import Testing
@testable import WorkoutRules

@Suite("Start in, an exercise swapped partway")
struct WorkoutPartsStartInTests {
    /// Push-up alone, three sets, the first logged, then swapped with its rest over.
    private static func swapped(at seconds: Double = 300) throws -> LiveWorkout {
        try JumpFixture.live(Workout(exercises: [
            JumpFixture.row("Push-up", sets: 3), JumpFixture.row("Plank"),
        ])).logged(at: 100).swapped(0, for: "Incline push-up", at: seconds)
    }

    @Test("The new exercise comes up as any exercise does, its first set after the old one's")
    func newExercise() throws {
        let live = try Self.swapped(at: 120)
        let set = try #require(live.currentSet)
        #expect(live.startIn(before: set) == LiveWorkout.startIn)
        let after = live.logged(at: 300)
        #expect(try after.startIn(before: #require(after.currentSet)) == 0)
    }

    @Test("In a superset each keeps the Start in it had, one running going on through a swap")
    func superset() throws {
        let steps = try PartsFixture.firstOfSuperset.steps()
        let (before, after) = (steps[2], steps[3])
        for live in [before, after] {
            #expect(try live.startIn(before: #require(live.currentSet)) == LiveWorkout.startIn)
            let next = live.logged(at: 400)
            #expect(try next.startIn(before: #require(next.currentSet)) == LiveWorkout.startIn)
        }
        // Round 2's Start in running as the exercise, or its partner, is swapped.
        let counting = try #require(before.handling(.arrived, at: JumpFixture.at(300)))
        #expect(counting.workoutSession.count != nil)
        for (row, name) in [(0, "Incline push-up"), (1, "Chin-up")] {
            let swapped = try counting.swapped(row, for: name, at: 302)
            #expect(swapped.workoutSession.count == counting.workoutSession.count)
        }
    }

    @Test("Swapped while up on its set, with no rest running, it begins its Start in")
    func upOnASet() throws {
        let live = try Self.swapped()
        #expect(live.workoutSession.count
            == SetCount(set: live.planned(0, 2), startClock: 300 + WatchFixture.lead))
    }
}
