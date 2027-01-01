import Foundation
import Testing
@testable import Session
@testable import WorkoutRules
@testable import WorkoutStore

/// A workout whose exercise was swapped partway, changed from the screen that shows it in parts:
/// each change lands on the workout's own row and round, never on the round the part calls it.
@Suite("Workout session, changes to an exercise shown in parts")
struct AppSessionPartsTests {
    /// A swapped workout, reached by the taps that make it, with the rows numbered as saved.
    enum Case: CaseIterable, CustomTestStringConvertible {
        case firstOfSuperset
        case secondOfSuperset
        case swappedBack

        var testDescription: String {
            switch self {
            case .firstOfSuperset: "A superset's first exercise after round 1"
            case .secondOfSuperset: "A superset's second exercise, the first's round 2 done"
            case .swappedBack: "Swapped back after a set as the other"
            }
        }

        /// Each swap, after so many sets logged since the last.
        struct Swap {
            let logs: Int
            let row: Int
            let exercise: String
        }

        var swaps: [Swap] {
            switch self {
            case .firstOfSuperset: [Swap(logs: 2, row: 0, exercise: "incline-push-up")]
            case .secondOfSuperset: [Swap(logs: 3, row: 1, exercise: "chin-up")]
            case .swappedBack: [
                    Swap(logs: 1, row: 0, exercise: "incline-push-up"),
                    Swap(logs: 1, row: 0, exercise: "push-up"),
                ]
            }
        }

        /// The workout's own sets logged, by row and round.
        var logged: [Spot] {
            switch self {
            case .firstOfSuperset: [Spot(0, 1), Spot(1, 1)]
            case .secondOfSuperset: [Spot(0, 1), Spot(1, 1), Spot(0, 2)]
            case .swappedBack: [Spot(0, 1), Spot(0, 2)]
            }
        }

        /// The workout's own set whose turn it is.
        var current: Spot {
            switch self {
            case .firstOfSuperset: Spot(0, 2)
            case .secondOfSuperset: Spot(1, 2)
            case .swappedBack: Spot(0, 3)
            }
        }
    }

    /// A row of the saved workout, from 0, and a round of it, from 1.
    struct Spot: Equatable {
        let row: Int
        let round: Int

        init(_ row: Int, _ round: Int) {
            self.row = row
            self.round = round
        }
    }

    /// Ten minutes ago, on a whole second: a sheet's edit is stored at the clock's now, and a
    /// workout from long before it would be left open (`LeftOpen`).
    private static let start = Date(
        timeIntervalSinceReferenceDate: (Date.now.timeIntervalSinceReferenceDate - 600).rounded(),
    )

    static func at(_ seconds: Double) -> Date {
        start.addingTimeInterval(seconds)
    }

    static func newRow(_ id: String, sets: Int = 3) throws -> WorkoutExercise {
        var row = try WorkoutExercise(
            exercise: #require(Exercise.builtIn(id: id)),
            weightUnit: .pounds,
        )
        row.plan.sets = sets
        return row
    }

    /// The session as `swapped` leaves it, each tap 10 s after the last, at `at(200)` or before.
    func session(_ swapped: Case, store: Store? = nil) throws -> AppSession {
        var rows = try [Self.newRow("push-up"), Self.newRow("plank")]
        if swapped != .swappedBack {
            try rows.insert(Self.newRow("pull-up"), at: 1)
        }
        var workout = Workout(name: "Upper", exercises: rows)
        if swapped != .swappedBack {
            workout.join(rows[0].id, .below)
        }
        let session = AppSession(workout: workout, store: store, namer: .muscleGroupsOnly)
        session.start(on: workout.id, at: Self.at(0))
        var clock = 0.0
        for step in swapped.swaps {
            for _ in 0 ..< step.logs {
                clock += 10
                try session.log(#require(session.parts?.shown.currentSet), at: Self.at(clock))
            }
            var edited = session.current
            try edited.swap(rows[step.row].id, for: Self.newRow(step.exercise), in: .builtIn)
            clock += 10
            session.send(.edited(edited), at: Self.at(clock))
        }
        try #require(session.parts?.isSplit == true)
        try #require(Self.logged(in: session) == swapped.logged)
        return session
    }

    /// The saved workout's sets logged, by row and round.
    static func logged(in session: AppSession) -> [Spot] {
        (session.workoutSession?.sets ?? []).compactMap { spot(of: $0.planned, in: session) }
    }

    private static func spot(of set: PlannedSet, in session: AppSession) -> Spot? {
        session.current.exercises.firstIndex { $0.id == set.row }.map { Spot($0, set.round) }
    }

    /// `spot`'s set as the screen shows it.
    private static func shown(_ spot: Spot, in session: AppSession) throws -> PlannedSet {
        let own = PlannedSet(
            row: session.current.exercises[spot.row].id,
            round: spot.round,
            side: nil,
        )
        let shown = try #require(session.parts).shown(own)
        try #require(shown != own, "Shown as it is, so nothing is tested")
        return shown
    }

    @Test(
        "The current set logs in its own round, and no other set does",
        arguments: Case.allCases,
    )
    func logs(swapped: Case) throws {
        let session = try session(swapped)
        let shown = try #require(session.parts).shown
        let current = try #require(shown.currentSet)
        for set in shown.workout.setOrder where set != current {
            session.log(set, at: Self.at(200))
        }
        // The saved workout's own name for the set, which a screen never holds.
        try session.log(#require(session.live?.currentSet), at: Self.at(200))
        #expect(Self.logged(in: session) == swapped.logged)

        session.log(current, at: Self.at(200))
        #expect(Self.logged(in: session) == swapped.logged + [swapped.current])
        let set = try #require(session.workoutSession?.sets.last)
        #expect(set.exerciseID == session.current.exercises[swapped.current.row].exercise.id)
    }

    @Test("Each set un-logged is the one taken back", arguments: Case.allCases)
    func unlogs(swapped: Case) throws {
        for spot in swapped.logged {
            let session = try session(swapped)
            try session.unlog(Self.shown(spot, in: session), at: Self.at(200))
            #expect(Self.logged(in: session) == swapped.logged.filter { $0 != spot })
        }
    }

    @Test(
        "Each set corrected is the one that reads so, still as the exercise it was done as",
        arguments: Case.allCases,
    )
    func corrects(swapped: Case) throws {
        let done = SetNumbers(target: .reps(4), weight: nil)
        for (index, spot) in swapped.logged.enumerated() {
            let session = try session(swapped)
            let before = try #require(session.workoutSession?.sets)
            try session.change(Self.shown(spot, in: session), to: done, at: Self.at(200))
            let after = try #require(session.workoutSession?.sets)
            #expect(after.indices.filter { after[$0] != before[$0] } == [index])
            #expect(after[index].numbers == done)
            #expect(after[index].exerciseID == before[index].exerciseID)
        }
        // The set whose turn it is, before it is logged.
        let session = try session(swapped)
        try session.change(Self.shown(swapped.current, in: session), to: done, at: Self.at(200))
        let own = try #require(session.workoutSession?.ownNumbers)
        #expect(Self.spot(of: own.set, in: session) == swapped.current)
        #expect(own.target == done.target)
    }

    @Test(
        "A jump back goes on at the set left, whichever part was tapped",
        arguments: Case.allCases,
    )
    func jumps(swapped: Case) throws {
        let session = try session(swapped)
        let plank = try #require(session.parts?.shown.workout.exercises.last)
        session.jump(to: plank.id, at: Self.at(200))
        #expect(try Self.spot(of: #require(session.live?.currentSet), in: session)
            == Spot(session.current.exercises.count - 1, 1))

        try session.jump(to: Self.shown(swapped.current, in: session).row, at: Self.at(210))
        #expect(try Self.spot(of: #require(session.live?.currentSet), in: session)
            == swapped.current)
        #expect(session.workoutSession?.jump?.row
            == session.current.exercises[swapped.current.row].id)
    }

    @Test(
        """
        A sheet's edit changes its own row, keeping the sets before its part, and a part already \
        done takes none
        """,
        arguments: Case.allCases,
    )
    func edits(swapped: Case) throws {
        let session = try session(swapped)
        let before = session.current
        let parts = try #require(session.parts)
        let index = swapped.current.row
        var item = try #require(parts.editable(before.exercises[index].id))
        let left = item.plan.sets
        item.plan.sets += 1
        item.plan.target = .reps(7)
        session.edit(before.id, row: item)
        // As that edit of the whole row goes, its partners' sets following in a superset.
        var row = before.exercises[index]
        row.plan.sets = 4
        row.plan.target = .reps(7)
        var expected = before
        expected.update(row)
        #expect(left < 3, "As many as the row has, so nothing is tested")
        #expect(session.current == expected)
        #expect(Self.logged(in: session) == swapped.logged)

        let done = try Self.shown(swapped.logged[0], in: session).row
        var finished = try #require(
            session.parts?.shown.workout.exercises.first { $0.id == done },
        )
        finished.plan.sets += 1
        session.edit(before.id, row: finished)
        #expect(session.current == expected)
    }

    @Test(
        "A set the Watch logs is stored as its own, and handed to the screen as it shows it",
        arguments: Case.allCases,
    )
    func hearsTheWatch(swapped: Case) throws {
        let session = try session(swapped)
        let shown = try Self.shown(swapped.current, in: session)
        var heard: [LiveWorkoutAction] = []
        session.attach(ShownScreen(id: UUID()) { action, store in
            heard.append(action)
            store()
        })
        try session.receive(.log(#require(session.live?.currentSet)), at: Self.at(200))
        #expect(heard == [.log(shown)])
        #expect(Self.logged(in: session) == swapped.logged + [swapped.current])
        // Taken back there too, and a jump to the exercise it was in.
        try session.receive(
            .unlog(#require(session.workoutSession?.sets.last?.planned)),
            at: Self.at(210),
        )
        #expect(heard.last == .unlog(shown))
        #expect(Self.logged(in: session) == swapped.logged)
        session.receive(
            .jump(to: session.current.exercises[swapped.current.row].id),
            at: Self.at(220),
        )
        #expect(heard.last == .jump(to: shown.row))
    }

    @Test("A part already done opens its sheet, as its set does, until its set is taken back")
    func opensADonePart() throws {
        let session = try session(.firstOfSuperset)
        let set = try Self.shown(Spot(0, 1), in: session)
        session.openRowSheet(RowSheet(id: set.row, set: session.opening(set, on: .target)))
        #expect(session.rowSheet?.set.map(session.set) == set)
        session.closeRowSheet()
        session.unlog(set, at: Self.at(200))
        #expect(session.parts?.isSplit == false)
        session.openRowSheet(RowSheet(id: set.row))
        #expect(session.rowSheet == nil)
    }
}
