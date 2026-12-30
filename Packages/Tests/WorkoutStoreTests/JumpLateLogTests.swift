import Foundation
import Testing
@testable import WorkoutStore

/// A set of the exercise left, logged on the Watch before it heard of a jump on the phone, and
/// heard with nothing logged since: kept at its own time, and nothing else changes.
@Suite("A late log after a jump")
struct JumpLateLogTests {
    /// The phone with a jump, and when the Watch logged the exercise left.
    struct Case: CustomTestStringConvertible {
        let name: String
        let logged: Int
        let target: Int
        let jumpAt: Double
        let countFrom: Double
        let lateAt: Double

        var testDescription: String {
            "\(name), logged at \(lateAt)"
        }
    }

    /// Bench's first set logged at 100, resting to 160, but where none is; the jump; and the
    /// count it lands on.
    static let cases = [("a timed set", 2), ("a reps set", 1)].flatMap { name, target in
        [199.0, 203, 215].map {
            Case(name: name, logged: 1, target: target, jumpAt: 200, countFrom: 206, lateAt: $0)
        } + [119.0, 130, 165, 175].map {
            Case(
                name: "\(name), in a rest",
                logged: 1,
                target: target,
                jumpAt: 120,
                countFrom: 167,
                lateAt: $0,
            )
        } + [19.0, 23, 35].map {
            Case(
                name: "\(name), nothing logged",
                logged: 0,
                target: target,
                jumpAt: 20,
                countFrom: 26,
                lateAt: $0,
            )
        }
    }

    private static func jumped(_ test: Case, counts: Bool = true) throws -> LiveWorkout {
        let plain = try JumpFixture.plain()
        let live = test.logged == 0 ? plain : plain.logged(1)
        let jumped = live.jumped(test.target, at: test.jumpAt)
        guard counts else { return jumped }
        let count = SetCount(set: jumped.planned(test.target, 1), startClock: test.countFrom)
        return jumped.did(.beginCount(count), at: test.countFrom)
    }

    @Test("The set is kept at its time; what is up, its count, and the rest stay", arguments: cases)
    func kept(_ test: Case) throws {
        for before in try [Self.jumped(test), Self.jumped(test, counts: false)] {
            let left = before.planned(0, test.logged + 1)
            let late = LinkAction(seq: 1, at: JumpFixture.at(test.lateAt), action: .log(left))
            var heard = before
            heard.workoutSession = try #require(before.applying(late))

            let kept = heard.workoutSession.sets.first { $0.planned == left }
            #expect(kept?.loggedAt == JumpFixture.at(test.lateAt))
            #expect(heard.workoutSession.sets.count == before.workoutSession.sets.count + 1)
            #expect(heard.currentSet == before.currentSet)
            #expect(heard.workoutSession.count == before.workoutSession.count)
            #expect(heard.workoutSession.jump == before.workoutSession.jump)
            for seconds in [test.lateAt, 131, 159, 170, 210, 240] where seconds >= test.lateAt {
                #expect(heard.rests(at: seconds) == before.rests(at: seconds), "At \(seconds)")
            }
            #expect(heard.applying(late) == heard.workoutSession, "Heard twice")
        }
    }

    @Test("A count begun before the workout's time started runs on from the same moment")
    func beforeTime() throws {
        let live = try #require(JumpFixture.plain().handling(.startLanded, at: JumpFixture.at(0)))
        let before = try #require(live.jumped(2, at: 3)
            .handling(.startLanded, at: JumpFixture.at(3)))
        let count = try #require(before.timedSet)
        let late = LinkAction(seq: 1, at: JumpFixture.at(7), action: .log(live.planned(0, 1)))
        var heard = before
        heard.workoutSession = try #require(before.applying(late))
        let after = try #require(heard.timedSet)
        #expect(heard.workoutSession.date(ofClock: after.endClock)
            == before.workoutSession.date(ofClock: count.endClock))
        #expect(!heard.rests(at: 8))
    }

    @Test(
        "The Watch's own copy, replaying its log on the phone's jump, ends the same",
        arguments: cases,
    )
    func onTheWatch(_ test: Case) throws {
        let phone = try Self.jumped(test)
        let plain = try JumpFixture.plain()
        let before = test.logged == 0 ? plain : plain.logged(1)
        let id = before.workoutSession.id
        var watch = LinkedWorkout()
        watch.take(Self.state(1, of: before), for: id)
        watch.act(.log(before.planned(0, test.logged + 1)), at: JumpFixture.at(test.lateAt))
        #expect(watch.live?.workoutSession.sets.count == test.logged + 1)

        watch.take(Self.state(2, of: phone), for: id)
        let action = try #require(watch.pending.first)
        let wrist = try #require(watch.live?.workoutSession)
        #expect(wrist == phone.applying(action))
        #expect(wrist.count == phone.workoutSession.count)
        #expect(watch.live?.currentSet == phone.currentSet)
    }

    private static func state(_ rev: Int, of live: LiveWorkout) -> LinkState {
        LinkState(rev: rev, watchSeq: 0, plan: live.workout, session: live.workoutSession)
    }

    @Test("Heard between two sets of the exercise jumped to, the next one gets no Start in")
    func midway() throws {
        let before = try JumpFixture.plain().logged(1).jumped(1, at: 200).logged(at: 300)
        let late = LinkAction(seq: 1, at: JumpFixture.at(370), action: .log(before.planned(0, 2)))
        var heard = before
        heard.workoutSession = try #require(before.applying(late))
        #expect(heard.current == "1.2")
        #expect(heard.workoutSession.sets.count == 3)
        #expect(heard.isCountDue == before.isCountDue)
        #expect(heard.situation(at: JumpFixture.at(371)) == before
            .situation(at: JumpFixture.at(371)))
    }

    @Test("Heard once the exercise jumped to is done, it goes in at its time, the rest running on")
    func afterFinished() throws {
        let before = try JumpFixture.plain().logged(1).jumped(1, at: 200)
            .logged(at: 300).logged(at: 400)
        #expect(before.current == "0.2")
        let late = LinkAction(seq: 1, at: JumpFixture.at(199), action: .log(before.planned(0, 2)))
        var heard = before
        heard.workoutSession = try #require(before.applying(late))
        #expect(heard.workoutSession.sets.map(\.planned) == [
            before.planned(0, 1), before.planned(0, 2),
            before.planned(1, 1), before.planned(1, 2),
        ])
        #expect(heard.current == "2.1")
        #expect(heard.rests(at: 459))
        #expect(!heard.rests(at: 462))
    }
}
