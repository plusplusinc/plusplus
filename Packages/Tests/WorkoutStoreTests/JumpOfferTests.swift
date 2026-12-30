import Foundation
import Testing
@testable import WorkoutStore

/// Which exercises a workout offers a jump to, which list their sets in their sheets, and which
/// bars are filled once an earlier set is taken back.
@Suite("What an exercise's sheet offers mid-workout")
struct JumpOfferTests {
    private static func offers(_ live: LiveWorkout) -> [Bool] {
        live.workout.exercises.map { live.offersJump(to: $0.id) }
    }

    private static func lists(_ live: LiveWorkout) -> [Bool] {
        live.workout.exercises.map { live.listsSets(of: $0.id) }
    }

    @Test("A jump goes to any exercise with a set left but the current one")
    func jump() throws {
        let live = try JumpFixture.plain()
        #expect(Self.offers(live) == [false, true, true])
        #expect(Self.offers(live.logged(2)) == [false, false, true])
        #expect(Self.offers(live.logged(1).jumped(2, at: 200)) == [true, true, false])
        #expect(Self.offers(live.logged(6)) == [false, false, false])
        #expect(!live.offersJump(to: UUID()))
    }

    @Test("The sets show on any exercise with one logged but the current one")
    func sets() throws {
        let live = try JumpFixture.plain()
        #expect(Self.lists(live.logged(1)) == [false, false, false])
        #expect(Self.lists(live.logged(1).jumped(2, at: 200)) == [true, false, false])
        #expect(Self.lists(live.logged(2)) == [true, false, false])
        #expect(Self.lists(live.logged(6)) == [true, true, true])
        #expect(try Self.lists(JumpFixture.sides().logged(1).jumped(1, at: 200)) == [true, false])
    }

    @Test("Neither, once the workout is over")
    func finished() throws {
        var live = try JumpFixture.plain().logged(2)
        live.workoutSession.endedAt = JumpFixture.at(500)
        #expect(Self.offers(live) == [false, false, false])
        #expect(Self.lists(live) == [false, false, false])
    }

    @Test("With the first of two logged sets taken back, the bars show the second done")
    func bars() throws {
        let live = try JumpFixture.live(Workout(exercises: [
            JumpFixture.row("Barbell bench press", sets: 3), JumpFixture.row("Push-up"),
        ])).logged(2)
        let row = live.workout.exercises[0].id
        let unlogged = live.did(.unlog(live.planned(0, 1)), at: 300)
        let bars = try #require(unlogged.bars(of: row))
        #expect(bars == RowProgress(done: 1, total: 3, doneSets: [1]))
        #expect(bars.afterSet == RowProgress(done: 2, total: 3))
    }

    @Test("With the first set taken back, a later one keeps its left side done")
    func halfBars() throws {
        let live = try JumpFixture.sides().logged(3)
        let unlogged = live.did(.unlog(live.planned(0, 1)), at: 400)
        let bars = try #require(unlogged.bars(of: live.workout.exercises[0].id))
        #expect(bars == RowProgress(total: 2, sidesDone: 0, doneSets: [], halfSets: [1]))
    }
}
