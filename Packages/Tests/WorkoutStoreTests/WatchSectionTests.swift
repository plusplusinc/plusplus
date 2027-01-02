import Foundation
import Testing
@testable import WorkoutRules

/// A workout's sections on the Watch: the name as one starts, and the list.
@Suite("Watch sections")
struct WatchSectionTests {
    /// The name that may show on the set page after `sets` sets and `then` seconds.
    private func name(after sets: Int, then: Double) throws -> String? {
        let (live, now) = WatchFixture.run(WatchFixture.sectionsWorkout, sets: sets, then: then)
        return try #require(live.watchFace(at: now)).opening?.name
    }

    @Test("A section's name comes up at the log that leads to it, and not once under way")
    func rest() throws {
        #expect(try name(after: 8, then: 0) == "Cool down on the mat with the kids")
        #expect(try name(after: 8, then: WatchFace.openingLength) != nil)
        #expect(try name(after: 8, then: WatchFace.openingLimit + 0.1) == nil)
        #expect(try name(after: 9, then: 0) == nil)
    }

    @Test("The first section's name comes up with the workout's \"Start in\"")
    func start() throws {
        #expect(try name(after: 0, then: 0) == "Warm up slowly, shoulders first")
        #expect(try name(after: 0, then: WatchFixture.lead + 1) == nil)
    }

    @Test("Nothing comes up between exercises of a section, for an unnamed one, or paused")
    func none() throws {
        #expect(try name(after: 2, then: 0) == nil)
        #expect(try name(after: 4, then: 0) == nil)
        var (live, now) = WatchFixture.sectionRest.live
        live.workoutSession = live.workoutSession.pausing(at: now)
        #expect(try #require(live.watchFace(at: now)).opening == nil)
    }

    @Test("A jump into a section brings its name up, and back to one begun does not")
    func jump() {
        var (live, now) = WatchFixture.run(WatchFixture.sectionsWorkout, sets: 1, then: 30)
        let rows = live.workout.exercises.map(\.id)
        live.workoutSession = live.jumping(to: rows[4], at: now)
        live.workoutSession = live.skippingRest(at: now)
        now += 1
        #expect(live.watchFace(at: now)?.opening?.name == "Cool down on the mat with the kids")
        live.workoutSession = live.jumping(to: rows[0], at: now)
        #expect(live.watchFace(at: now)?.opening == nil)
    }

    @Test("The list marks each section's first row, an unnamed one with no name")
    func list() {
        let rows = WatchFixture.sectionRest.live.0.watchList()
        #expect(rows.map(\.opens) == [
            "Warm up slowly, shoulders first", nil, "", nil, "Cool down on the mat with the kids",
        ])
        let swapped = WatchFixture.sectionSwap.live.0.watchList().suffix(2)
        #expect(swapped.map(\.name) == ["Barbell bench press", "Push-up"])
        #expect(swapped.map(\.opens) == ["Cool down on the mat with the kids", nil])
        #expect(WatchFixture.set.live.0.watchList().allSatisfy { $0.opens == nil })
    }
}
