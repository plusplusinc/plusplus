import Foundation
import Testing
@testable import Session
@testable import WorkoutRules
@testable import WorkoutStore

/// Workouts taken through swaps, logs, and the rest in an order drawn from a seed, every tap made
/// as the screen makes it, on the sets and rows it shows. After each, the stored sets are checked
/// by their own ids, which the parts never touch: the set that was shown is the one that changed,
/// under the exercise it was done as, and no other set moved, went, or came twice.
extension AppSessionPartsTests {
    /// SplitMix64: the same taps for the same seed, on any machine.
    struct Seeded: RandomNumberGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var mixed = state
            mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
            mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
            return mixed ^ (mixed >> 31)
        }
    }

    /// A stored set by what must never change under another set's tap.
    struct Kept: Equatable {
        let id: UUID
        let set: PlannedSet
        let exerciseID: String
        let numbers: SetNumbers

        init(_ logged: LoggedSet) {
            id = logged.id
            set = logged.planned
            exerciseID = logged.exerciseID
            numbers = logged.numbers
        }
    }

    /// A workout under way, the moment of the tap being made, and the sets stored before it.
    struct Tapping {
        /// The seed and the step, for a failure to name.
        let name: String
        let session: AppSession
        let now: Date
        let before: [Kept]

        var after: [Kept] {
            AppSessionPartsTests.kept(in: session)
        }

        /// The workout as the screen shows it.
        func shown() throws -> LiveWorkout {
            try #require(session.parts).shown
        }

        func says(_ failure: String) -> Comment {
            "\(name): \(failure)"
        }
    }

    /// Reps, a time, and a side at a time, with and without a weight.
    private static let pool = [
        "push-up", "incline-push-up", "decline-push-up", "pull-up", "chin-up", "goblet-squat",
        "plank", "side-plank", "dumbbell-row",
    ]

    /// Push-up and Pull-up in a superset of 3 rounds, Bulgarian split squat a side at a time,
    /// then Plank, started.
    private static func started() throws -> AppSession {
        let rows = try [
            newRow("push-up", sets: 3), newRow("pull-up", sets: 3),
            newRow("bulgarian-split-squat", sets: 2), newRow("plank", sets: 2),
        ]
        var workout = Workout(name: "Upper", exercises: rows)
        workout.join(rows[0].id, .below)
        let session = AppSession(workout: workout, store: nil, namer: .muscleGroupsOnly)
        session.start(on: workout.id, at: at(0))
        return session
    }

    /// 12 workouts of 40 taps: about half the taps land on a workout shown in parts, up to six
    /// rows more than it has.
    @Test("Through random swaps, logs, and edits, each stored set is the one the screen showed")
    func randomTaps() throws {
        for seed in UInt64(1) ... 12 {
            var random = Seeded(state: seed)
            let session = try Self.started()
            var clock = 0.0
            for step in 1 ... 40 {
                guard session.workoutSession != nil else { break }
                // Longer than a count run out takes (`runOutCount`), so time never runs back.
                clock += Double(Int.random(in: 60 ... 120, using: &random))
                let tapping = Tapping(
                    name: "seed \(seed), step \(step)",
                    session: session,
                    now: Self.at(clock),
                    before: Self.kept(in: session),
                )
                let tap = try Self.tap(tapping, using: &random)
                try Self.check(session, "\(tapping.name), \(tap)")
            }
            try Self.finishAndStartAgain(session, at: Self.at(clock + 100), "seed \(seed)")
        }
    }

    /// One tap, picked by `random`, made on what the screen shows. Returns its name.
    private static func tap(_ tapping: Tapping, using random: inout Seeded) throws -> String {
        switch Int.random(in: 0 ..< 100, using: &random) {
        case 0 ..< 38: try log(tapping, fromWatch: false)
        case 38 ..< 44: try log(tapping, fromWatch: true)
        case 44 ..< 53: try unlog(tapping, using: &random)
        case 53 ..< 62: try correct(tapping, using: &random)
        case 62 ..< 66: try changeSetUp(tapping)
        case 66 ..< 74: try jump(tapping, using: &random)
        case 74 ..< 88: try swap(tapping, using: &random)
        case 88 ..< 96: try step(tapping, using: &random)
        case 96 ..< 99: runOutCount(tapping)
        default: remove(tapping, using: &random)
        }
    }
}

// MARK: - The taps

extension AppSessionPartsTests {
    /// The key's log of the set up, or the Watch's, which names the workout's own set.
    private static func log(_ tapping: Tapping, fromWatch: Bool) throws -> String {
        let session = tapping.session
        guard let own = session.live?.currentSet, let current = try tapping.shown().currentSet,
              let row = session.current.exercises.first(where: { $0.id == own.row })
        else { return "nothing to log" }
        if fromWatch {
            session.receive(.log(own), at: tapping.now)
        } else {
            session.log(current, at: tapping.now)
        }
        let (before, after) = (tapping.before, tapping.after)
        let name = "log \(row.exercise.name) \(own.round)\(fromWatch ? " on the Watch" : "")"
        #expect(Array(after.prefix(before.count)) == before, tapping.says("\(name) changed a set"))
        #expect(after.count == before.count + 1, tapping.says("\(name) stored none, or two"))
        #expect(after.last?.set == own, tapping.says("\(name) landed on another round"))
        #expect(
            after.last?.exerciseID == row.exercise.id,
            tapping.says("\(name) was stored as another exercise"),
        )
        return name
    }

    /// Un-log set, from the sheet of a set shown as logged: it, and the other side of it where
    /// both go, told by their ids.
    private static func unlog(_ tapping: Tapping, using random: inout Seeded) throws -> String {
        let shown = try tapping.shown()
        guard let logged = shown.workoutSession.sets.randomElement(using: &random),
              let offer = shown.unlogOffer(for: logged.planned)
        else { return "nothing to un-log" }
        let taken = shown.workoutSession.sets
            .filter { $0.planned.wholeSet == logged.planned.wholeSet }.map(\.id)
        tapping.session.unlog(offer.set, at: tapping.now)
        let (before, after) = (tapping.before, tapping.after)
        let gone = before.filter { !after.contains($0) }.map(\.id)
        let name = "un-log \(logged.exerciseName ?? "") \(logged.round)"
        #expect(
            !gone.isEmpty && gone.allSatisfy(taken.contains),
            tapping.says("\(name) took another set, or none"),
        )
        #expect(
            after == before.filter { !gone.contains($0.id) },
            tapping.says("\(name) changed a set left"),
        )
        return name
    }

    /// A logged set's numbers put right in its sheet.
    private static func correct(_ tapping: Tapping, using random: inout Seeded) throws -> String {
        guard let logged = try tapping.shown().workoutSession.sets.randomElement(using: &random)
        else { return "nothing to correct" }
        let numbers = logged.numbers.bumped
        tapping.session.change(logged.planned, to: numbers, at: tapping.now)
        let (before, after) = (tapping.before, tapping.after)
        let name = "correct \(logged.exerciseName ?? "") \(logged.round)"
        #expect(after.map(\.id) == before.map(\.id), tapping.says("\(name) added or took a set"))
        for (was, now) in zip(before, after) where was.id != logged.id {
            #expect(was == now, tapping.says("\(name) changed another set"))
        }
        #expect(
            after.first { $0.id == logged.id }?.numbers.target == numbers.target,
            tapping.says("\(name) missed its set"),
        )
        return name
    }

    /// The numbers the set up will be logged at, changed in its sheet before its log.
    private static func changeSetUp(_ tapping: Tapping) throws -> String {
        let (session, shown) = try (tapping.session, tapping.shown())
        guard let current = shown.currentSet, let own = session.live?.currentSet,
              let numbers = shown.numbers(of: current)?.bumped
        else { return "nothing up" }
        session.change(current, to: numbers, at: tapping.now)
        #expect(tapping.after == tapping.before, tapping.says("the set up's change changed a set"))
        if let held = session.workoutSession?.ownNumbers {
            #expect(held.set == own, tapping.says("the set up's change went to another set"))
        }
        return "change the set up"
    }

    /// Jump to here, from the sheet of any row shown.
    private static func jump(_ tapping: Tapping, using random: inout Seeded) throws -> String {
        let shown = try tapping.shown()
        guard let row = shown.workout.exercises.randomElement(using: &random)
        else { return "no row" }
        let offered = shown.offersJump(to: row.id)
        tapping.session.jump(to: row.id, at: tapping.now)
        let name = "jump to \(row.exercise.name)"
        #expect(tapping.after == tapping.before, tapping.says("\(name) changed a set"))
        if offered {
            #expect(
                try tapping.shown().currentSet?.row == row.id,
                tapping.says("\(name) went elsewhere"),
            )
        }
        return name
    }

    /// Swap exercise…, where the row's sheet offers it, and half the time a set from a Watch that
    /// hadn't heard of it.
    private static func swap(_ tapping: Tapping, using random: inout Seeded) throws -> String {
        let (session, shown) = try (tapping.session, tapping.shown())
        let offering = session.current.exercises.filter { shown.offersSwap(of: $0.id) }
        guard let row = offering.randomElement(using: &random),
              let next = pool.filter({ $0 != row.exercise.id }).randomElement(using: &random)
        else { return "no swap offered" }
        var edited = session.current
        try edited.swap(row.id, for: newRow(next, sets: 3), in: .builtIn)
        session.send(.edited(edited), at: tapping.now)
        let name = "swap \(row.exercise.name) for \(next)"
        #expect(tapping.after == tapping.before, tapping.says("\(name) changed a logged set"))
        guard Bool.random(using: &random) else { return name }
        let round = Int.random(in: 1 ... 5, using: &random)
        try logLate(row, round: round, sides: .random(in: 1 ... 2, using: &random), tapping)
        return "\(name), then \(row.exercise.name) \(round) from the Watch"
    }

    /// The Watch's log of `row`'s set, or one side of it or both, made before it heard of a swap.
    private static func logLate(
        _ row: WorkoutExercise,
        round: Int,
        sides: Int,
        _ tapping: Tapping,
    ) throws {
        let numbers = row.plannedNumbers(round: round)
        for side in row.sides.prefix(sides) {
            let set = PlannedSet(row: row.id, round: round, side: side)
            var action = LinkAction(seq: 1, at: tapping.now, action: .log(set))
            action.action.logged = WireLogged(LoggedSet(
                row: row.id,
                exerciseID: row.exercise.id,
                exerciseName: row.exercise.name,
                round: round,
                side: side,
                numbers: numbers,
                plannedNumbers: numbers,
                loggedAt: tapping.now,
            ))
            tapping.session.receiveWhole(action)
        }
    }

    /// One set more or fewer in the sheet of a row shown, as its Sets row steps it.
    private static func step(_ tapping: Tapping, using random: inout Seeded) throws -> String {
        let session = tapping.session
        let parts = try #require(session.parts)
        let open = parts.shown.workout.exercises.compactMap { parts.editable($0.id) }
        guard var item = open.randomElement(using: &random),
              let row = session.current.exercises.first(where: { $0.id == parts.row(of: item.id) })
        else { return "no row to edit" }
        let by = item.canStep(.sets, by: .down) && Bool.random(using: &random) ? -1 : 1
        item.plan.sets += by
        let own = try #require(parts.storing(item))
        var edited = session.current
        edited.update(own)
        session.send(.edited(edited), at: tapping.now)
        let sets = session.current.exercises.first { $0.id == row.id }?.plan.sets
        let name = "\(by > 0 ? "add" : "take") a set of \(row.exercise.name)"
        #expect(sets == row.plan.sets + by, tapping.says("\(name) stepped its row by another"))
        #expect(tapping.after == tapping.before, tapping.says("\(name) changed a logged set"))
        #expect(
            session.parts?.editable(item.id) != nil,
            tapping.says("\(name) left its sheet nothing to edit"),
        )
        return name
    }

    /// A timed set's count, begun and run out while the app was away.
    private static func runOutCount(_ tapping: Tapping) -> String {
        let session = tapping.session
        let own = session.live?.currentSet
        session.beginCount(at: tapping.now)
        session.catchUp(at: tapping.now.addingTimeInterval(55))
        let (before, after) = (tapping.before, tapping.after)
        #expect(Array(after.prefix(before.count)) == before, tapping.says("a count changed a set"))
        #expect(
            after.count == before.count
                || after.dropFirst(before.count).map(\.set) == [own].compactMap(\.self),
            tapping.says("a count run out logged another set"),
        )
        return "count run out"
    }

    /// Remove, as the row's swipe and its sheet offer it: on the part with sets left.
    private static func remove(_ tapping: Tapping, using random: inout Seeded) -> String {
        let session = tapping.session
        guard session.current.exercises.count > 2,
              let row = session.current.exercises.randomElement(using: &random)
        else { return "no row to remove" }
        var edited = session.current
        edited.remove(row.id)
        session.send(.edited(edited), at: tapping.now)
        let name = "remove \(row.exercise.name)"
        #expect(tapping.after == tapping.before, tapping.says("\(name) took a logged set"))
        return name
    }
}

extension SetNumbers {
    /// One more rep, second, or the same distance: numbers that fit the same plan.
    fileprivate var bumped: Self {
        var bumped = self
        switch target {
        case let .reps(reps): bumped.target = .reps(reps + 1)
        case let .time(seconds): bumped.target = .time(seconds: seconds + 1)
        case .distance: break
        }
        return bumped
    }
}
