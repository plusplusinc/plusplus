import Foundation
import Testing
@testable import WorkoutStore

/// JSON written by the build before a set could carry its own numbers, in `Fixtures/WireV1`,
/// kept as it was written: the values in it, and a copy the Watch saved on that build, still
/// read, though a message of that version is now dropped (`LinkMessage.version`). Never edit
/// those files; a change that needs to is a change to the wire's version.
extension LinkedWorkoutTests {
    static let row = UUID(uuidString: "00000000-0000-0000-0000-00000000000B")!

    /// The value in the fixture `name`, after checking it encodes back to the same JSON, so
    /// decoding dropped nothing and this build sends it as that build did.
    static func readBack<Value: Codable>(_: Value.Type, from name: String) throws -> Value {
        let url = try #require(Bundle.module.url(forResource: "Fixtures", withExtension: nil))
            .appending(path: "WireV1/\(name).json")
        let json = try String(contentsOf: url, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let value = try JSONDecoder().decode(Value.self, from: Data(json.utf8))
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        #expect(try String(bytes: encoder.encode(value), encoding: .utf8) == json)
        return value
    }

    @Test("A message and a Watch's saved copy written before a set had numbers of its own read")
    func readsTheWireBeforeNumbers() throws {
        let set = PlannedSet(row: Self.row, round: 1, side: nil)

        let actions = try Self.readBack(LinkMessage.self, from: "actions")
        guard case let .actions(sent) = actions.body else {
            Issue.record("Expected actions")
            return
        }
        #expect(sent.map(\.action.action) == [.log(set)])

        let state = try Self.readBack(LinkMessage.self, from: "state")
        guard case let .state(held) = state.body else {
            Issue.record("Expected a state")
            return
        }
        #expect(held.session.session.sets.map(\.planned) == [set])

        let linked = try Self.readBack(LinkedWorkout.self, from: "linked")
        #expect(linked.pending.map(\.action.action) == [.log(set)])
        #expect(linked.live?.workoutSession.sets.map(\.planned) == [set])
    }

    @Test("A log at the plan's numbers is sent as before")
    func logSentAsBefore() throws {
        let action = WireAction(.log(PlannedSet(row: Self.row, round: 1, side: nil)))
        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(action))
        let keys = try #require(object as? [String: Any]).keys
        #expect(Set(keys) == ["kind", "set"])
    }
}
