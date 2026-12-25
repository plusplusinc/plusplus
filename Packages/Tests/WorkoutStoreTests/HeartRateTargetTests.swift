import Foundation
import Testing
@testable import WorkoutStore

/// The heart rate a ride is held to: which rows have one, what carries it, and the link's copy.
@Suite("Heart rate target")
struct HeartRateTargetTests {
    private static let own = HeartRateTarget.range(HeartRateRange(low: 118, high: 136))
    private static let zones = [
        HeartRateRange(low: nil, high: 113),
        HeartRateRange(low: 114, high: 132),
        HeartRateRange(low: 133, high: nil),
    ]

    @Test("A ride starts with none set, held to zone 2, and nothing else has a target")
    func starts() {
        for exercise in Exercise.builtIn {
            let target = exercise.defaultPlan(in: .pounds).heartRateTarget
            #expect(target == (exercise.course == .bike ? .neverSet : nil), "\(exercise.name)")
        }
        #expect(HeartRateTarget.neverSet.range(in: Self.zones) == Self.zones[1])
        #expect(HeartRateTarget.neverSet.range(in: []) == nil)
    }

    @Test("A zone is the person's own, and one they don't have is no target")
    func resolves() {
        #expect(HeartRateTarget.zone(1).range(in: Self.zones) == Self.zones[0])
        #expect(HeartRateTarget.zone(3).range(in: Self.zones) == Self.zones[2])
        #expect(HeartRateTarget.zone(4).range(in: Self.zones) == nil)
        #expect(HeartRateTarget.zone(2).range(in: []) == nil)
        #expect(HeartRateTarget.off.range(in: Self.zones) == nil)
        #expect(Self.own.range(in: []) == HeartRateRange(low: 118, high: 136))
    }

    @Test("A range reads with one end or both")
    func reads() {
        let locale = Locale(identifier: "en_US")
        #expect(Self.zones.map { $0.text(locale: locale) } == ["≤ 113", "114–132", "≥ 133"])
        #expect(Self.zones.map { $0.spoken(locale: locale) }
            == ["113 or less", "114 to 132", "133 or more"])
    }

    @Test("A wheel turned past the other pushes it, so the low stays below the high")
    func turns() {
        let range = HeartRateRange(low: 118, high: 136)
        #expect(range.turning(low: 125) == HeartRateRange(low: 125, high: 136))
        #expect(range.turning(low: 136) == HeartRateRange(low: 136, high: 137))
        #expect(range.turning(high: 110) == HeartRateRange(low: 109, high: 110))
        for low in HeartRateRange.lows {
            #expect(HeartRateRange.highs.contains(range.turning(low: low).wheels.high))
        }
        for high in HeartRateRange.highs {
            #expect(HeartRateRange.lows.contains(range.turning(high: high).wheels.low))
        }
    }

    @Test("Only a ride's sheet has Heart rate, after its time and before its rest")
    func sheetParts() throws {
        let ride = try WorkoutExercise.builtIn("Stationary bike ride")
        let plank = try WorkoutExercise.builtIn("Plank")
        let workout = Workout(exercises: [ride, plank])
        #expect(workout.sheetParts(of: ride.id)
            == [.plan(.sets), .plan(.target), .heartRate, .plan(.rest)])
        #expect(!workout.sheetParts(of: plank.id).contains(.heartRate))
    }

    @Test("An edit's target lands on a plan changed meanwhile, and stays through another's")
    func merges() throws {
        let base = try DistanceTests.row("cycling", in: .pounds).plan
        var edited = base
        edited.heartRateTarget = Self.own
        var meanwhile = base
        meanwhile.sets = 4
        let merged = meanwhile.merging(edited, since: base)
        #expect(merged.sets == 4)
        #expect(merged.heartRateTarget == Self.own)
        #expect(edited.merging(meanwhile, since: base) == merged)
        #expect(base.merging(meanwhile, since: base).heartRateTarget == .neverSet)
    }

    @Test(
        "A ride reread through a changed list of exercises has its target, or none set, still",
        arguments: [HeartRateTarget.neverSet, .zone(2), .off],
    )
    func rereads(target: HeartRateTarget) throws {
        var row = try DistanceTests.row("cycling", in: .pounds)
        row.plan.heartRateTarget = target
        let read = Workout(exercises: [row]).read(as: ExerciseList(created: []))
        #expect(read.exercises.map(\.plan.heartRateTarget) == [target])
    }

    @Test("A ride added again starts at the target it was last set to")
    func lastSet() throws {
        let row = try DistanceTests.row("cycling", in: .pounds)
        var plan = row.plan
        plan.heartRateTarget = .off
        let last = LastNumbers(plan, setAt: .now)
        let start = row.exercise
            .startingPlan(in: .pounds, lastSet: last, lastLogged: nil, on: nil)
        #expect(start.heartRateTarget == .off)

        // Another ride's sets changed, its target never set, leaves the one last set.
        let sets = LastNumbers(row.plan, setAt: .now, keeping: last)
        #expect(sets.numbers.heartRateTarget == .off)
        let never = LastNumbers(row.plan, setAt: .now)
        #expect(never.numbers.heartRateTarget == nil)
        #expect(row.exercise.startingPlan(in: .pounds, lastSet: never, lastLogged: nil, on: nil)
            .heartRateTarget == .neverSet)
    }

    /// `workout` as the Watch reads it.
    private static func wrist(_ workout: Workout) throws -> [ExercisePlan] {
        let sent = try JSONEncoder().encode(WirePlan(workout, zones: zones))
        return try JSONDecoder().decode(WirePlan.self, from: sent).workout.exercises.map(\.plan)
    }

    @Test("The Watch is sent the beats a minute a target means, open ends too, and none for none")
    func wire() throws {
        var ride = try DistanceTests.row("cycling", in: .pounds)
        let targets: [(HeartRateTarget?, HeartRateRange?)] = [
            (.neverSet, Self.zones[1]),
            (.zone(1), Self.zones[0]),
            (.zone(2), Self.zones[1]),
            (.zone(3), Self.zones[2]),
            (Self.own, HeartRateRange(low: 118, high: 136)),
            (.zone(5), nil),
            (.off, nil),
        ]
        for (target, range) in targets {
            ride.plan.heartRateTarget = target
            let plan = try #require(Self.wrist(Workout(exercises: [ride])).first)
            #expect(plan.heartRateTarget == range.map { .range($0) })
        }
    }

    @Test("A Watch before targets reads the rest of a ride, and a phone before them sends none")
    func olderBuilds() throws {
        // A row as a build before targets reads it.
        struct OlderRow: Codable {
            var name: String
            var sets: Int
            var target: WireTarget
            var rest: Int
        }
        struct OlderPlan: Codable {
            var rows: [OlderRow]
        }

        let ride = try DistanceTests.row("cycling", in: .pounds)
        let sent = try JSONEncoder()
            .encode(WirePlan(Workout(exercises: [ride]), zones: Self.zones))
        let read = try JSONDecoder().decode(OlderPlan.self, from: sent)
        #expect(read.rows.map(\.name) == [ride.exercise.name])
        #expect(read.rows.map(\.target.target) == [ride.plan.target])

        let without = try JSONEncoder().encode(WirePlan(Workout(exercises: [ride])))
        #expect(String(bytes: without, encoding: .utf8)?.contains("heartRate") == false)
        #expect(try JSONDecoder().decode(WirePlan.self, from: without)
            .workout.exercises[0].plan.heartRateTarget == nil)
    }
}
