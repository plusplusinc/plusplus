import Foundation
import SwiftData
import Testing
@testable import WorkoutRules
@testable import WorkoutStore

/// The section a set was done in: which one it keeps, over Finish, later changes to the workout,
/// the Watch, and a relaunch, and how Log lists it.
@Suite("Sections of logged sets")
struct LoggedSectionTests: StoreFixture {
    let container: ModelContainer
    /// Push-up in "Slowly, shoulders first", then Plank and another Push-up in one with no name.
    private let workout: Workout
    private static let start = at(1000)
    private static let early = "Slowly, shoulders first"

    init() throws {
        container = try .inMemory()
        var workout = try Workout(
            name: "Before anyone else is up",
            exercises: ["Push-up", "Plank", "Push-up"].map { try .builtIn($0) { $0.sets = 2 } },
        )
        workout.startSection(at: workout.exercises[1].id)
        workout.renameSection(workout.sections[0].id, to: Self.early)
        self.workout = workout
    }

    private func set(_ row: Int, _ round: Int = 1) -> PlannedSet {
        PlannedSet(row: workout.exercises[row].id, round: round, side: nil)
    }

    /// `workout` with `sets` logged 100 s apart.
    private func live(_ workout: Workout, _ sets: [PlannedSet]) throws -> LiveWorkout {
        var live = LiveWorkout(workout: workout, workoutSession: WorkoutSession(
            workoutID: workout.id,
            workoutName: workout.name,
            startedAt: Self.start,
        ))
        for (index, set) in sets.enumerated() {
            let row = try #require(workout.exercises.first { $0.id == set.row })
            let time = Self.start + Double(index + 1) * 100
            live.workoutSession = live.logging(set, of: row, at: time)
        }
        return live
    }

    private func names(_ session: WorkoutSession) -> [String?] {
        session.sets.map { $0.section?.name }
    }

    @Test("At Finish each set is in its exercise's section then, one taken out in the one it had")
    func finish() throws {
        var live = try live(workout, [set(0), set(1), set(2)])
        #expect(names(live.workoutSession) == [Self.early, "", ""])
        live.workout.renameSection(workout.sections[1].id, to: "Floor")
        live.workout.exercises.removeLast()
        #expect(names(live.finishing(at: Self.start + 600)) == [Self.early, "Floor", ""])
    }

    @Test("Log keeps a day's sections once the workout's are renamed or removed")
    func laterChanges() throws {
        let finished = try live(workout, [set(0), set(1), set(2)]).finishing(at: Self.start + 600)
        var changed = workout
        changed.renameSection(workout.sections[0].id, to: "Warm up")
        changed.removeSection(workout.sections[1].id)
        let items = finished.items(in: .builtIn, of: changed)
        #expect(items.sections == workout.sections)
        #expect(items == finished.items(in: .builtIn, of: workout))
        #expect(finished.items(in: .builtIn, of: nil).sections == workout.sections)
    }

    @Test("An exercise done in two sections is listed in each, with the sets done there")
    func twoSections() throws {
        let sets = [set(0), set(1), set(2), set(0, 2)]
        let items = try live(workout, sets).finishing(at: Self.start + 600)
            .items(in: .builtIn, of: workout)
        #expect(items.map(\.name) == ["Push-up", "Plank", "Push-up"])
        #expect(items.map(\.logged.rounds.count) == [2, 1, 1])
        #expect(items.map(\.section?.name) == [Self.early, "", ""])
        #expect(Set(items.map(\.id)).count == 3)
    }

    @Test("One done in two sections, then taken out, is listed in each as a row of its own")
    func takenOutOfTwoSections() throws {
        var live = try live(workout, [set(0)])
        live.workout.exercises[0].sectionID = workout.sections[1].id
        let row = live.workout.exercises[0]
        live.workoutSession = live.logging(set(0, 2), of: row, at: Self.start + 300)
        live.workout.exercises.removeFirst()
        let items = live.finishing(at: Self.start + 600).items(in: .builtIn, of: live.workout)
        #expect(items.map(\.name) == ["Push-up", "Push-up"])
        #expect(items.map(\.section?.name) == [Self.early, ""])
        #expect(Set(items.map(\.id)).count == 2)
        // With no other Push-up in the workout to stand in for either.
        live.workout.exercises.removeAll { $0.exercise.name == "Push-up" }
        let alone = live.finishing(at: Self.start + 600).items(in: .builtIn, of: live.workout)
        #expect(Set(alone.map(\.id)).count == 2)
    }

    @Test("A set heard from the Watch after Finish is in its exercise's section that day")
    func lateSet() throws {
        var finished = try live(workout, [set(0), set(1)])
        finished.workoutSession = finished.finishing(at: Self.start + 600)
        finished.workout.renameSection(workout.sections[0].id, to: "Warm up")
        let late = LinkAction(seq: 1, at: Self.start + 300, action: .log(set(0, 2)))
        let joined = finished.joining([late])
        #expect(names(joined) == [Self.early, "", Self.early])
    }

    @Test("A set heard after Finish of a day with no sections has none, whatever there is now")
    func lateSetWithoutSections() throws {
        var plain = workout
        workout.sections.forEach { plain.removeSection($0.id) }
        var finished = try live(plain, [set(0)])
        finished.workoutSession = finished.finishing(at: Self.start + 600)
        finished.workout = workout
        let late = LinkAction(seq: 1, at: Self.start + 300, action: .log(set(1)))
        #expect(names(finished.joining([late])) == [nil, nil])
    }

    @Test("""
    A set of an exercise removed on the phone keeps the section the Watch had it in; from a \
    Watch build before sections, that of its other sets
    """, arguments: [true, false])
    func rowGone(watchHasSections: Bool) throws {
        let wrist = try live(workout, [set(0)])
        var linked = LinkedWorkout()
        linked.take(
            LinkState(rev: 1, watchSeq: 0, plan: workout, session: wrist.workoutSession),
            for: wrist.workoutSession.id,
        )
        linked.act(.log(set(0, 2)), at: Self.start + 300)
        var action = try #require(linked.pending.first)
        #expect(action.action.logged?.section?.name == Self.early)
        if !watchHasSections {
            action.action.logged?.section = nil
        }
        var phone = wrist
        phone.workout.exercises.removeFirst()
        #expect(try names(#require(phone.applying(action))) == [Self.early, Self.early])
    }

    @Test("""
    An exercise swapped partway has both in its section, in the workout, on the Watch, and in \
    Log, with one the Watch did before it heard of the swap
    """)
    func swapped() throws {
        var live = try live(workout, [set(0)])
        try live.workout.swap(
            set(0).row, for: .builtIn("Pull-up") { $0.sets = 2 }, in: .builtIn,
        )
        let shown = live.parts.shown.workout
        #expect(shown.exercises.map(\.exercise.name) == ["Push-up", "Pull-up", "Plank", "Push-up"])
        #expect(shown.sections.map { shown.rows(in: $0.id).count } == [2, 2])
        let heard = try Self.sent(WirePlan(live.workout)).workout
        let wrist = LiveWorkout(workout: heard, workoutSession: live.workoutSession)
        #expect(wrist.parts.shown.workout.exercises.map(\.sectionID)
            == shown.exercises.map(\.sectionID))

        let second = try #require(live.workout.exercises.first)
        live.workoutSession = live.logging(set(0, 2), of: second, at: Self.start + 300)
        let items = live.finishing(at: Self.start + 600).items(in: .builtIn, of: live.workout)
        #expect(items.map(\.name) == ["Push-up", "Pull-up"])
        #expect(items.map(\.section?.name) == [Self.early, Self.early])

        // The Watch's own log of the exercise swapped out, in the swapped one's place.
        let logged = try #require(live.workoutSession.sets.last)
        #expect(logged.done(as: live.workoutSession.sets[0]).section?.name == Self.early)
    }

    @Test("The plan reaches the Watch with its sections, and without any is sent as before them")
    func plan() throws {
        #expect(try Self.sent(WirePlan(workout)).workout.sections == workout.sections)
        #expect(try Self.sent(WirePlan(workout)).workout.exercises.map(\.sectionID)
            == workout.exercises.map(\.sectionID))
        var plain = workout
        workout.sections.forEach { plain.removeSection($0.id) }
        let text = try String(data: JSONEncoder().encode(WirePlan(plain)), encoding: .utf8)
        #expect(text?.contains("section") == false)
    }

    @Test("A Watch build before sections reads the rest, and its sets land in the phone's")
    func olderWatch() throws {
        /// What that build keeps of a state: all but the keys it doesn't know.
        func older(_ value: Any) -> Any {
            if let object = value as? [String: Any] {
                object.filter { !["sections", "sectionID", "section"].contains($0.key) }
                    .mapValues(older)
            } else if let list = value as? [Any] {
                list.map(older)
            } else {
                value
            }
        }
        var phone = try live(workout, [set(0)])
        let state = LinkState(
            rev: 1, watchSeq: 0, plan: workout, planRev: 1, session: phone.workoutSession,
        )
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(state))
        let read = try JSONDecoder().decode(
            LinkState.self,
            from: JSONSerialization.data(withJSONObject: older(json)),
        )
        var wrist = LinkedWorkout()
        wrist.take(read, for: phone.workoutSession.id)
        #expect(!wrist.lacksPlan)
        let shown = try #require(wrist.live)
        #expect(shown.workout.exercises.map(\.id) == workout.exercises.map(\.id))
        #expect(shown.watchList().allSatisfy { $0.opens == nil })

        wrist.act(.log(set(0, 2)), at: Self.start + 300)
        wrist.act(.log(set(1)), at: Self.start + 400)
        for action in wrist.pending {
            phone.workoutSession = try #require(phone.applying(action))
        }
        let finished = phone.finishing(at: Self.start + 600)
        #expect(names(finished) == [Self.early, Self.early, ""])
    }

    private static func sent(_ plan: WirePlan) throws -> WirePlan {
        try JSONDecoder().decode(WirePlan.self, from: JSONEncoder().encode(plan))
    }

    @Test("A finished workout comes back with each set's section, and keeps them as it's corrected")
    func relaunches() async throws {
        let finished = try live(workout, [set(0), set(1)]).finishing(at: Self.start + 600)
        let store = relaunch()
        try await store.save(workout)
        try await store.save(finished)
        var read = try #require(try await relaunch().finishedWorkoutSessions().first)
        #expect(read == finished)
        let fewer = SetNumbers(target: .reps(3), weight: nil)
        read = read.correcting(read.sets[0].planned, to: fewer)
        try await relaunch().save(read)
        #expect(try await relaunch().finishedWorkoutSessions() == [read])
        #expect(names(read) == [Self.early, ""])
    }
}
