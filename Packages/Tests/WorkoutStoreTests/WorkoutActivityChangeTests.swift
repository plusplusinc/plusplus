import Foundation
import Testing
@testable import WorkoutStore

/// The Live Activity's value after a tap changes a rest or pauses a count, and the shape it is
/// encoded in.
extension WorkoutActivityTests {
    @Test("+15 s moves a rest's end fifteen seconds on, still running")
    func restExtended() throws {
        var (live, now) = WatchFixture.resting.live
        live.workoutSession = live.extendingRest(by: 15, at: now)
        let count = try #require(try Self.state(live, at: now).count)
        #expect(count.kind == .rest)
        #expect(count.runs)
        #expect(abs(count.end.timeIntervalSince(now) - 43) < 0.01)
    }

    @Test("A rest skipped holds the time it had, then gives way to the set up, with no count")
    func restSkipped() throws {
        var (live, now) = WatchFixture.resting.live
        live.workoutSession = live.skippingRest(at: now)
        let held = try Self.state(live, at: now)
        #expect(held.isResting)
        let count = try #require(held.count)
        #expect(count.kind == .rest)
        #expect(!count.runs)
        #expect(try abs(#require(count.held) - 28) < 0.01)
        let change = try #require(live.activityChange(after: now))
        #expect(change.timeIntervalSince(now) < 1)
        let after = try Self.state(live, at: change)
        #expect(!after.isResting)
        #expect(after.count == nil)
        #expect(after.place == .init(word: "Set", number: 2, total: 3))
        #expect(after.bars == [[.done], [.current], [.toDo]])
    }

    @Test("Paused mid-count, a timed set's count holds the seconds it had, however long paused")
    func pausedMidTimedSet() throws {
        var (live, now) = WatchFixture.timed.live
        let left = try #require(live.timedSet)
            .remaining(atClock: live.workoutSession.clock(at: now))
        live.workoutSession = live.workoutSession.pausing(at: now)
        let state = try Self.state(live, at: now + 30)
        #expect(state.isPaused)
        #expect(!state.isResting)
        let count = try #require(state.count)
        #expect(count.kind == .timedSet)
        #expect(!count.runs)
        #expect(try abs(#require(count.held) - left) < 0.01)
        #expect(try Self.state(live, at: now + 90) == state)
    }

    @Test("Paused in \"Start in\", it holds its seconds left and the timed set's count whole")
    func pausedInStartIn() throws {
        var (live, now) = WatchFixture.run(WatchFixture.plankWorkout, sets: 0, then: 0)
        let running = try #require(try Self.state(live, at: now).startInEnd)
        now += 1
        live.workoutSession = live.workoutSession.pausing(at: now)
        let state = try Self.state(live, at: now + 30)
        #expect(state.isPaused)
        let count = try #require(state.count)
        #expect(count.kind == .timedSet)
        #expect(count.held == 60)
        let heldStartIn = try #require(state.heldStartIn)
        #expect(abs(heldStartIn - running.timeIntervalSince(now)) < 0.01)
        #expect(heldStartIn > 0)
    }

    /// The widget extension decodes this value with its own copy of the type
    /// (`WorkoutActivity/WorkoutActivityState.swift`), which no test target can compile beside
    /// this one. A field added, renamed, or removed here fails this test until the copy and the
    /// keys below change with it.
    @Test("Its encoded keys and cases are the ones the widget extension's copy decodes")
    func encodedShape() throws {
        let date = WatchFixture.start
        var ended = WorkoutActivityState(
            line: "Rest",
            figures: [],
            bars: [[.done]],
            timeStart: date,
            heldTime: 0,
            whenCountEnds: [],
            hadHeartRate: true,
            isPaused: false,
            isResting: true,
            isRestBeforeExercise: true,
            isFinishing: false,
        )
        ended.next = .named("Overhead press", detail: "5 reps 45 lb")
        let state = WorkoutActivityState(
            line: "Plank",
            figures: [.init(number: "45", unit: "seconds")],
            bars: [[.done, .current], [.toDo]],
            place: .init(word: "Set", number: 1, total: 2),
            side: "Left",
            next: .named("5 reps 45 lb"),
            nextOnceUp: .init(label: nil, text: "last set"),
            timeStart: date,
            heldTime: 12,
            count: .init(kind: .timedSet, start: date, end: date + 45, held: 45),
            startInEnd: date,
            heldStartIn: 3,
            nextCount: .init(kind: .timedSet, start: date + 50, end: date + 95, held: nil),
            whenCountEnds: [ended],
            heartRate: 124,
            hadHeartRate: true,
            isPaused: true,
            isResting: false,
            isRestBeforeExercise: false,
            isFinishing: false,
        )
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(WorkoutActivityState.self, from: data) == state)
        let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(Set(json.keys) == [
            "line", "figures", "bars", "place", "side", "next", "nextOnceUp", "timeStart",
            "heldTime", "count", "startInEnd", "heldStartIn", "nextCount", "whenCountEnds",
            "heartRate", "hadHeartRate", "isPaused", "isResting", "isRestBeforeExercise",
            "isFinishing",
        ])
        let inner = try #require((json["whenCountEnds"] as? [[String: Any]])?.first)
        let next = try #require(inner["next"] as? [String: Any])
        #expect(Set(next.keys) == ["label", "text", "detail"])
        let count = try #require(json["count"] as? [String: Any])
        #expect(Set(count.keys) == ["kind", "start", "end", "held"])
        #expect(count["kind"] as? String == "timedSet")
        #expect(WorkoutActivityState.Count.Kind.rest.rawValue == "rest")
        let place = try #require(json["place"] as? [String: Any])
        #expect(Set(place.keys) == ["word", "number", "total"])
        let figure = try #require((json["figures"] as? [[String: Any]])?.first)
        #expect(Set(figure.keys) == ["number", "unit"])
        #expect(json["bars"] as? [[String]] == [["done", "current"], ["toDo"]])
    }
}
