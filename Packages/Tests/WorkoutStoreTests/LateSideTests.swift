import Foundation
import Testing
@testable import WorkoutRules

/// A set done a side at a time on the wrist, heard by a phone that had already swapped its
/// exercise: what was done is kept, and its round is one set.
@Suite("A side logged on the Watch before it heard of a swap")
struct LateSideTests {
    private static let split = "Bulgarian split squat"

    /// `name` and its sets, 3 of them, then Plank.
    private static func live(_ name: String) throws -> LiveWorkout {
        try JumpFixture.live(Workout(exercises: [
            JumpFixture.row(name, sets: 3), JumpFixture.row("Plank"),
        ]))
    }

    /// The first `count` sets of `wrist`, as it sends them, logged from `at(20)` on.
    private static func sent(_ count: Int, by wrist: LiveWorkout) throws -> [LinkAction] {
        var wrist = wrist
        return try (1 ... count).map { index in
            let set = try #require(wrist.currentSet)
            wrist = wrist.logged(at: 10 + Double(index) * 10)
            var action = LinkAction(
                seq: index,
                at: JumpFixture.at(10 + Double(index) * 10),
                action: .log(set),
            )
            action.action.logged = try WireLogged(#require(wrist.workoutSession.sets.last))
            return action
        }
    }

    private static func hearing(_ actions: [LinkAction], _ live: LiveWorkout) throws
        -> LiveWorkout
    {
        var live = live
        for action in actions {
            live.workoutSession = try #require(live.applying(action))
        }
        return live
    }

    /// Each round Log lists, by the exercise it lists it under.
    private static func rounds(_ live: LiveWorkout) -> [String: [Int]] {
        let items = live.workoutSession.loggedExercises(in: .builtIn)
        return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.rounds.map(\.round)) })
    }

    @Test("It is kept, and is its round's set: the new exercise has the rounds after", arguments: [
        ("Push-up", 1), ("Push-up", 2), ("Side plank", 1), ("Side plank", 2),
    ])
    func isItsRoundsSet(name: String, sides: Int) throws {
        let before = try Self.live(Self.split)
        let phone = try before.swapped(0, for: name, at: 5)
        var live = try Self.hearing(Self.sent(sides, by: before), phone)
        #expect(live.workoutSession.sets.map(\.exerciseName)
            == Array(repeating: Self.split, count: sides))
        #expect(live.currentSet?.wholeSet == live.planned(0, 2))
        #expect(live.parts.shown.finishedRows.count == 1)
        #expect(live.parts.shown.currentSet?.round == 1)
        while live.currentSet != nil {
            live = live.logged(at: 100 + Double(live.workoutSession.sets.count) * 100)
        }
        #expect(Self.rounds(live) == [Self.split: [1], name: [2, 3], "Plank": [1, 2]])
        #expect(live.setsTally.done == live.setsTally.total)
        #expect(live.parts.shown.setsTally == live.setsTally)
    }

    /// Only a set logged begins a round: a count running, or "Start in", has done nothing yet.
    @Test("It is kept over the new exercise's count, which goes with its round", arguments: [
        ("Plank", 1), ("Plank", 2), ("Side plank", 1), ("Side plank", 2),
    ])
    func isKeptOverACount(name: String, sides: Int) throws {
        let before = try Self.live(Self.split)
        var phone = try before.swapped(0, for: name, at: 5)
        phone.workoutSession = phone.beginningCount(at: JumpFixture.at(6))
        #expect(phone.workoutSession.count != nil)
        let live = try Self.hearing(Self.sent(sides, by: before), phone)
        #expect(live.workoutSession.sets.map(\.exerciseName)
            == Array(repeating: Self.split, count: sides))
        #expect(live.currentSet?.wholeSet == live.planned(0, 2))
        #expect(live.workoutSession.count?.set.round != 1)
    }

    @Test("A round the phone has logged as the new exercise stays that one's", arguments: [
        (split, "Push-up", 2), (split, "Side plank", 2), ("Push-up", split, 1),
    ])
    func phoneBegan(old: String, new: String, sent: Int) throws {
        let before = try Self.live(old)
        let phone = try before.swapped(0, for: new, at: 5).logged(at: 8)
        let live = try Self.hearing(Self.sent(sent, by: before), phone)
        #expect(live.workoutSession.sets == phone.workoutSession.sets)
    }
}
