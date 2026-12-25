import Foundation
import Testing
@testable import WorkoutStore

/// A jump on the link: what the Watch hears, and a set it logged before it heard.
@Suite("Jump on the link")
struct JumpLinkTests {
    private static func sent<Value: Codable>(_ value: Value) throws -> Value {
        try JSONDecoder().decode(Value.self, from: JSONEncoder().encode(value))
    }

    @Test("A session's jump arrives, one with none is sent as before, and one without reads")
    func session() throws {
        let live = try JumpFixture.sides()
        let jumped = live.jumped(1, at: 5).workoutSession
        #expect(try Self.sent(WireSession(jumped)).session == jumped)
        let data = try JSONEncoder().encode(WireSession(live.workoutSession))
        let keys = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any]).keys
        #expect(!keys.contains("jump"))
        #expect(try JSONDecoder().decode(WireSession.self, from: data).session.jump == nil)
    }

    @Test("Both actions read back as sent")
    func actions() throws {
        let live = try JumpFixture.sides()
        for action in [
            WorkoutAction.jump(to: live.workout.exercises[1].id),
            .unlog(live.planned(0, 1)),
            .unlog(live.planned(0, 1, .right)),
        ] {
            #expect(try Self.sent(WireAction(action)).action == action)
        }
    }

    @Test("A set the Watch logged before it heard of the jump is kept, and the jump stands")
    func lateLog() throws {
        let live = try JumpFixture.plain().logged(1)
        let jumped = live.jumped(2, at: 200)
        let late = LinkAction(seq: 1, at: JumpFixture.at(199), action: .log(live.planned(0, 2)))
        var heard = jumped
        heard.workoutSession = try #require(jumped.applying(late))
        #expect(heard.workoutSession.sets.map(\.planned) == [
            live.planned(0, 1), live.planned(0, 2),
        ])
        #expect(heard.order == ["2.1", "2.2", "1.1", "1.2"])
    }

    @Test("A count begun on the Watch after a jump is logged by a Finish the phone heard first")
    func lateCount() throws {
        let jumped = try JumpFixture.plain().logged(1).jumped(2, at: 200)
        let count = SetCount(set: jumped.planned(2, 1), startClock: 206)
        let late = LinkAction(seq: 1, at: JumpFixture.at(200), action: .beginCount(count))
        let finished = jumped.did(.finish, at: 216)
        #expect(finished.joining([late]).sets.last?.numbers.target == .time(seconds: 10))
    }
}
