import Foundation
import Testing
@testable import WorkoutStore

/// What a set's sheet offers to take back, in which words, and what taking it back leaves.
@Suite("Un-log in a set's sheet")
struct UnlogOfferTests {
    @Test("A set with no sides: the set once logged, nothing before")
    func plain() throws {
        let live = try JumpFixture.plain().logged(1)
        let offer = try #require(live.unlogOffer(for: live.planned(0, 1)))
        #expect(offer.set == live.planned(0, 1))
        #expect(offer.text == "Un-log set")
        #expect(live.unlogOffer(for: live.planned(0, 2)) == nil)
    }

    @Test("Only the left logged: the left, from either side", arguments: [Side.left, .right])
    func left(side: Side) throws {
        let live = try JumpFixture.sides().logged(1)
        let offer = try #require(live.unlogOffer(for: live.planned(0, 1, side)))
        #expect(offer.set == live.planned(0, 1, .left))
        #expect(offer.text == "Un-log left")
        let unlogged = live.did(.unlog(offer.set), at: 200)
        #expect(unlogged.workoutSession.sets.isEmpty)
        #expect(unlogged.current == "0.1L")
        #expect(unlogged.workoutSession.ownNumbers == nil)
    }

    @Test("Both sides logged: the set, from either side", arguments: [Side.left, .right])
    func both(side: Side) throws {
        let live = try JumpFixture.sides().logged(2)
        let offer = try #require(live.unlogOffer(for: live.planned(0, 1, side)))
        #expect(offer.set == live.planned(0, 1))
        #expect(offer.text == "Un-log set")
        #expect(live.did(.unlog(offer.set), at: 300).workoutSession.sets.isEmpty)
    }

    @Test("The left logged, then left for another exercise: still the left alone")
    func leftElsewhere() throws {
        let live = try JumpFixture.sides().logged(1).jumped(1, at: 200)
        #expect(live.unlogOffer(for: live.planned(0, 1, .left))?.text == "Un-log left")
        // Its place in the sheet's line opens the left's own sheet.
        #expect(live.line(of: live.workout.exercises[0].id).map(\.set) == [
            live.planned(0, 1, .left), nil,
        ])
        #expect(live.setsToStep(in: live.planned(0, 1)) == [live.planned(0, 1, .left)])
    }

    @Test("Nothing once the workout is over")
    func finished() throws {
        var live = try JumpFixture.plain().logged(1)
        live.workoutSession.endedAt = JumpFixture.at(500)
        #expect(live.unlogOffer(for: live.planned(0, 1)) == nil)
    }
}
