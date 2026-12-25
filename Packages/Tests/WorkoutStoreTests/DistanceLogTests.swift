import Foundation
import Testing
@testable import WorkoutStore

/// A distance once its set is done: logged by the key, read in Log, taken up by the next row,
/// and sent between the phone and the Watch, a build of either before distances among them.
@Suite("Distance logged")
struct DistanceLogTests {
    private static let locale = DistanceTests.locale
    private static let mile = SetTarget.distance(Distance(1, .miles))
    private static let twoMiles = SetTarget.distance(Distance(2, .miles))

    /// Two runs of a mile, as Start begins them.
    private static func started() throws -> LiveWorkout {
        var row = try DistanceTests.row("running", in: .pounds)
        row.plan.sets = 2
        return SetNumbersTests.live(Workout(exercises: [row]))
    }

    @Test("A distance has no count: its key logs it, at its plan or at its own")
    func logs() throws {
        let live = try Self.started()
        let set = try #require(live.currentSet)
        #expect(live.sheetParts(of: set) == [.target])
        let begun = live.handling(.did(.beginCount(SetCount(set: set, startClock: 1))), at: .now)
        #expect((begun ?? live).timedSet == nil)

        let planned = try #require(live.handling(.did(.log(set)), at: SetNumbersTests.at(10)))
        #expect(planned.workoutSession.sets.first?.numbers.target == Self.mile)
        let farther = SetNumbers(target: Self.twoMiles, weight: nil)
        let own = try #require(live.handling(
            .did(.log(set, done: farther)),
            at: SetNumbersTests.at(10),
        ))
        #expect(own.workoutSession.sets.first?.numbers == farther)
        #expect(own.workoutSession.sets.first?.plannedNumbers.target == Self.mile)
        #expect(own.line(of: set.row).map { $0.label(resting: false, locale: Self.locale).full }
            == ["2", "1"])
    }

    @Test("The Watch and the Lock Screen's card show how far over its unit, with no count")
    func watchAndCard() throws {
        let face = try WatchFaceTests.face(.distance)
        #expect(face.name == "Running")
        #expect(face.caption == "2 of 4")
        #expect(face.middle == .figures([PlanFigure(number: "1.5", unit: "mi")]))
        #expect(face.key == .log("Log set"))
        let card = try WorkoutActivityTests.state(.distance)
        #expect(WorkoutActivityTests.figures(card) == ["1.5|mi"])
        #expect(card.count == nil)
    }

    @Test("Numbers that fit no distance log the set's own distance, not its plan's")
    func misfit() throws {
        let live = try Self.started()
        let set = try #require(live.currentSet)
        let changed = try #require(live.handling(
            .did(.change(set, to: SetNumbers(target: Self.twoMiles, weight: nil))),
            at: SetNumbersTests.at(5),
        ))
        let logged = try #require(changed.handling(
            .did(.log(set, done: SetNumbers(target: .reps(0), weight: nil))),
            at: SetNumbersTests.at(10),
        ))
        #expect(logged.workoutSession.sets.first?.numbers.target == Self.twoMiles)
    }

    @Test("Log reads a run's distance, its gain, and a set short of its plan")
    func log() throws {
        let session = LogFixture.workoutSession(daysAgo: 0, [
            LogFixture.set("running", round: 1, Self.twoMiles),
            LogFixture.set("running", round: 2, Self.mile, planned: Self.twoMiles),
        ])
        let run = try #require(session.loggedExercises(in: DistanceTests.list(.pounds)).first)
        #expect(run.topSet.numbers.target == Self.twoMiles)
        #expect(run.offPlan(locale: Self.locale) == "Planned 2 miles, under plan")

        let mile = TopSet(SetNumbers(target: Self.mile, weight: nil))
        let gained = run.topSet.change(from: mile)
        #expect(gained == .up(.distance(Distance(1, .miles))))
        #expect(mile.change(from: run.topSet) == .down(.distance(Distance(1, .miles))))
        #expect(mile.change(from: mile) == .same)
        let timed = TopSet(SetNumbers(target: .time(seconds: 600), weight: nil))
        #expect(mile.change(from: timed) == .changed)

        let metric = try #require(
            session.loggedExercises(in: DistanceTests.list(.kilograms)).first,
        )
        #expect(metric.topSet.numbers.target.text(locale: Self.locale) == "3.22\u{a0}km")
    }

    @Test("A new row starts at the distance last logged")
    func lastLogged() throws {
        let row = try DistanceTests.row("running", in: .pounds)
        let session = LogFixture.workoutSession(daysAgo: 0, [
            LogFixture.set("running", Self.twoMiles, row: row.id),
        ])
        let start = row.exercise.startingPlan(
            in: .pounds,
            lastSet: nil,
            lastLogged: session.lastLogged("running"),
            on: row,
        )
        #expect(start.target == Self.twoMiles)
    }

    @Test("Added again, a run whose sets differ starts each at the distance last logged for it")
    func lastLoggedEach() throws {
        var row = try DistanceTests.row("running", in: .pounds)
        row.plan.sets = 3
        row.plan.rest = .byHand(seconds: 200)
        row.setVariable(true, .target)
        let session = LogFixture.workoutSession(daysAgo: 0, [
            LogFixture.set("running", round: 1, Self.twoMiles, row: row.id),
            // Logged once the app read in kilometers.
            LogFixture.set("running", round: 2, .distance(Distance(5, .kilometers)), row: row.id),
        ])
        let start = row.exercise.startingPlan(
            in: .pounds,
            lastSet: LastNumbers(row.plan, setAt: .distantPast),
            lastLogged: session.lastLogged("running"),
            on: row,
        )
        let again = WorkoutExercise(exercise: row.exercise, plan: start)
        let targets = (1 ... 3).map { again.plannedNumbers(round: $0).target }
        #expect(targets[0] == Self.twoMiles)
        #expect(targets[1].isSame(as: .distance(Distance(5, .kilometers))))
        #expect(targets[1].distanceUnit == .miles)
        #expect(targets[2] == Self.mile, "not done, it keeps its own")
        #expect(start.rest == row.exercise.defaultPlan(in: .pounds).rest)
    }

    @Test("Distances last set stay beside the reps and time an exercise was set at before")
    func lastSet() throws {
        let timed = LastNumbers(
            ExercisePlan(sets: 1, target: .time(seconds: 600)),
            setAt: .distantPast,
        )
        let far = LastNumbers(
            ExercisePlan(sets: 1, target: Self.twoMiles),
            setAt: .now,
            keeping: timed,
        )
        #expect(far.numbers.distance == Distance(2, .miles))
        #expect(far.numbers.seconds == 600)
        let start = try DistanceTests.row("running", in: .pounds).exercise
            .startingPlan(in: .pounds, lastSet: far, lastLogged: nil, on: nil)
        #expect(start.target == Self.twoMiles)
    }

    @Test("The Watch is sent each distance in the unit shown, and each set's own")
    func wire() throws {
        var row = try DistanceTests.row("running", in: .pounds)
        row.plan.sets = 2
        row.setVariable(true, .target)
        row.set(.target, round: 2, to: 1.5)
        let shown = Workout(exercises: [row]).weighed(as: DistanceTests.list(.kilograms))
        for workout in [Workout(exercises: [row]), shown] {
            let read = try JSONDecoder().decode(
                WirePlan.self,
                from: JSONEncoder().encode(WirePlan(workout)),
            )
            let watch = try #require(read.workout.exercises.first)
            #expect(watch.exercise.distanceUnit == workout.exercises[0].exercise.distanceUnit)
            for round in 1 ... 2 {
                #expect(watch.plannedNumbers(round: round)
                    == workout.exercises[0].plannedNumbers(round: round))
            }
        }
    }

    @Test(
        "The shortest and longest distances read the same on the Watch in the other unit",
        arguments: [
            (WeightUnit.kilograms, 0.1, WeightUnit.pounds),
            (.pounds, 200, .kilograms),
        ],
    )
    func wireEnds(unit: WeightUnit, end: Double, shown: WeightUnit) throws {
        var row = try DistanceTests.row("running", in: unit)
        row.plan.sets = 2
        row.setVariable(true, .target)
        row.set(.target, round: 1, to: end)
        let phone = Workout(exercises: [row]).weighed(as: DistanceTests.list(shown)).exercises[0]
        let watch = WirePlan(Workout(exercises: [phone])).workout.exercises[0]
        #expect(watch.plannedNumbers(round: 1) == phone.plannedNumbers(round: 1))
    }

    /// `sent` as a build before distances reads it and sends it back, without their fields.
    private static func throughOlderBuild<Value: Codable>(_ sent: Value) throws -> Value {
        func stripped(_ value: Any) -> Any {
            if let object = value as? [String: Any] {
                return object
                    .filter { !["distance", "distanceUnit", "setDistances"].contains($0.key) }
                    .mapValues(stripped)
            }
            return (value as? [Any])?.map(stripped) ?? value
        }
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(sent))
        return try JSONDecoder().decode(
            Value.self,
            from: JSONSerialization.data(withJSONObject: stripped(json)),
        )
    }

    @Test("A Watch before distances shows 0 reps, and a set it logs is kept at its distance")
    func olderWatch() throws {
        let phone = try Self.started()
        let now = SetNumbersTests.at(10)
        let state = LinkState(
            rev: 1,
            watchSeq: 0,
            plan: phone.workout,
            session: phone.workoutSession,
        )
        var linked = LinkedWorkout()
        try linked.take(Self.throughOlderBuild(state), for: phone.workoutSession.id)
        let wrist = try #require(linked.live)
        let set = try #require(wrist.currentSet)
        #expect(wrist.workout.exercises[0].plan.target == .reps(0))

        linked.act(.log(set), at: now)
        linked.act(.change(set, to: SetNumbers(target: .reps(3), weight: nil)), at: now + 5)
        var heard = phone
        for action in try Self.throughOlderBuild(linked.pending) {
            heard.workoutSession = heard.applying(action) ?? heard.workoutSession
        }
        #expect(heard.workoutSession.sets.count == 1)
        #expect(heard.workoutSession.sets.first?.numbers.target == Self.mile)
    }
}
