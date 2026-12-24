import Foundation
import Testing
@testable import WorkoutStore

/// A distance turned on the Watch's crown.
extension SetTurnTests {
    /// The built-in `id` planned `distance` a set, its first set up, `unit` the app's.
    private static func going(
        _ distance: Distance,
        _ id: Exercise.ID = "running",
        in unit: WeightUnit = .pounds,
    ) throws -> LiveWorkout {
        var row = try DistanceTests.row(id, in: unit)
        row.plan.target = .distance(distance)
        return SetNumbersTests.live(Workout(exercises: [row]))
    }

    @Test("A distance turns a tick of the phone's ruler a detent, and is logged there", arguments: [
        (Distance(1, .miles), "running", 5, Distance(1.5, .miles)),
        (Distance(1.4, .miles), "running", -3, Distance(1.1, .miles)),
        (Distance(3.11, .miles), "running", 1, Distance(3.2, .miles)),
        (Distance(500, .meters), "rowing", 3, Distance(650, .meters)),
    ])
    func distanceSteps(
        from: Distance,
        id: Exercise.ID,
        steps: Int,
        to: Distance,
    ) throws {
        var live = try Self.going(from, id)
        let set = try #require(live.currentSet)
        #expect(try Self.turned(live, .target, by: steps).target == .distance(to))

        let action = try #require(live.turning(.target, of: set, by: steps))
        #expect(WireAction(action).action == action)
        live.workoutSession = try #require(live.applying(action, at: SetNumbersTests.at(5)))
        live.workoutSession = try #require(live.applying(.log(set), at: SetNumbersTests.at(6)))
        #expect(live.workoutSession.sets.first?.numbers.target == .distance(to))
        #expect(live.workoutSession.sets.first?.plannedNumbers.target == .distance(from))
    }

    @Test("Every detent from the shortest distance up is that tenth, or that 50 m, exactly")
    func distanceTicks() throws {
        let running = try Self.going(Distance(0.1, .miles))
        let rowing = try Self.going(Distance(50, .meters), "rowing")
        for steps in 1 ... 40 {
            #expect(try Self.turned(running, .target, by: steps).target
                == .distance(Distance(Double(steps + 1) / 10, .miles)))
            #expect(try Self.turned(rowing, .target, by: steps).target
                == .distance(Distance(Double(steps + 1) * 50, .meters)))
        }
    }

    @Test("A distance shown in the app's other unit turns to that unit's marks")
    func otherDistanceUnit() throws {
        let live = try Self.going(Distance(1, .miles), in: .kilograms)
        // 1 mi reads 1.61 km.
        #expect(try Self.turned(live, .target, by: 1).target
            == .distance(Distance(1.7, .kilometers)))
    }

    @Test("A distance stops at its range's ends, and the steps left reach them exactly")
    func distanceLimits() throws {
        let live = try Self.going(Distance(1.5, .miles))
        let set = try #require(live.currentSet)
        let left = live.turns(.target, of: set)
        #expect(left == -14 ... 1985)
        #expect(try Self.turned(live, .target, by: left.lowerBound).target
            == .distance(Distance(0.1, .miles)))
        #expect(try Self.turned(live, .target, by: left.upperBound).target
            == .distance(Distance(200, .miles)))
    }

    @Test("Each number the crown can take is named for what it is")
    func turnNames() throws {
        #expect(try WatchFaceTests.face(.set).turnNames == ["Reps", "Weight"])
        #expect(try WatchFaceTests.face(.distance).turnNames == ["Distance"])
    }
}
