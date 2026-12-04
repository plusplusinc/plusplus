import Foundation
import SwiftData
import Testing
@testable import Session
@testable import WorkoutStore

/// A moving edit, as a ruler dragged or coasting, saves far less than once a step, and a value
/// let go of is never more than a moment from the store: while a finger holds it, its newest
/// step each `heldSaveInterval`; as the finger lifts on a flick, the value it will land on; at
/// rest, the last step only if it ended somewhere else. Saves are counted as the store's history
/// transactions, each a change CloudKit would send. The beat runs on a `StepClock`.
@Suite("Workout session, held saves")
struct AppSessionHeldSaveTests {
    private let container: ModelContainer
    private let clock = StepClock()

    init() throws {
        container = try WorkoutStoreContainer.make(mode: .inMemory, schema: Store.schema)
    }

    private func relaunch() -> Store {
        Store(modelContainer: container)
    }

    /// How many saves have landed in the store.
    private func saves() throws -> Int {
        try ModelContext(container)
            .fetchHistory(HistoryDescriptor<DefaultHistoryTransaction>())
            .count
    }

    /// The bench press, saved at its starting weight, open in a session.
    private func benchSession() async throws -> (AppSession, Workout) {
        let exercise = try #require(Exercise.builtIn(id: "barbell-bench-press"))
        let bench = WorkoutExercise(exercise: exercise, weightUnit: .pounds)
        let workout = Workout(name: "Upper", exercises: [bench])
        let session = AppSession(workout: workout, store: relaunch(), namer: .muscleGroupsOnly)
        session.beatClock = clock
        session.save(workout)
        await session.writesLanded()
        return (session, workout)
    }

    /// `workout` with its one row at `weight`.
    private static func weighing(_ workout: Workout, _ weight: Double) -> Workout {
        var edited = workout
        edited.exercises[0].setWeight(weight)
        return edited
    }

    private func storedWeight(_ id: Workout.ID) async throws -> Double? {
        // Read without opening it, which stores when it was opened: a save of its own.
        try await relaunch().workoutsByRecency(weightUnit: .pounds).first { $0.id == id }?
            .exercises.first?.plan.weight?.amount
    }

    /// Steps `session` through `weights`, a tick a frame, each frame long enough for the last
    /// save to land, as on the phone.
    private func ticks(_ session: AppSession, _ workout: Workout, _ weights: [Double]) async {
        for weight in weights {
            session.save(Self.weighing(workout, weight))
            await session.writesLanded()
        }
    }

    /// Moves the beat on one interval, and returns once the held save it sends has landed.
    private func beat(_ session: AppSession) async {
        await clock.sleeper()
        clock.advance(by: AppSession.heldSaveInterval)
        await clock.sleeper()
        await session.writesLanded()
    }

    private static func steps(from start: Double, count: Int) -> [Double] {
        (0 ..< count).map { start + Double($0) / 2 }
    }

    @Test("A flick saves once, as the finger lifts, the value it will land on")
    func flickSavesItsLanding() async throws {
        let (session, workout) = try await benchSession()
        let before = try saves()
        session.holdSaves(true)
        await ticks(session, workout, Self.steps(from: 50, count: 6))
        #expect(try saves() == before)
        session.saveLanding(Self.weighing(workout, 70))
        await session.writesLanded()
        #expect(try await storedWeight(workout.id) == 70)
        await ticks(session, workout, Self.steps(from: 53, count: 35))
        session.holdSaves(false)
        await session.writesLanded()
        let landed = try saves() - before
        #expect(landed == 1, "\(landed) saves")
        #expect(try await storedWeight(workout.id) == 70)
    }

    @Test("A ruler caught mid-coast saves again where it rests")
    func caughtMidCoast() async throws {
        let (session, workout) = try await benchSession()
        let before = try saves()
        session.holdSaves(true)
        await ticks(session, workout, [50, 50.5])
        session.saveLanding(Self.weighing(workout, 70))
        await ticks(session, workout, Self.steps(from: 51, count: 10))
        session.holdSaves(true)
        await ticks(session, workout, [55, 54.5])
        session.holdSaves(false)
        await session.writesLanded()
        #expect(try await storedWeight(workout.id) == 54.5)
        let landed = try saves() - before
        // The landing, the value under the finger as it caught the ruler, and the rest.
        #expect(landed == 3, "\(landed) saves")
    }

    @Test("A finger held down saves its newest step once a beat, and none in between")
    func heldFingerSavesOnABeat() async throws {
        let (session, workout) = try await benchSession()
        let before = try saves()
        session.holdSaves(true)
        await ticks(session, workout, [50, 50.5, 51])
        #expect(try saves() == before)
        await beat(session)
        #expect(try await storedWeight(workout.id) == 51)
        await beat(session)
        #expect(try saves() - before == 1, "a beat with nothing new saves nothing")
        await ticks(session, workout, [51.5, 52])
        await beat(session)
        #expect(try await storedWeight(workout.id) == 52)
        session.holdSaves(false)
        await session.writesLanded()
        #expect(try saves() - before == 2, "rest at what was saved saves nothing")
    }

    @Test("A held step stays unsaved until a beat or something ends it")
    func heldStaysUnsaved() async throws {
        let (session, workout) = try await benchSession()
        let before = try saves()
        session.holdSaves(true)
        session.save(Self.weighing(workout, 60))
        await session.writesLanded()
        #expect(try saves() == before)
        #expect(session.current.exercises[0].plan.weight?.amount == 60)
        session.holdSaves(false)
    }

    /// What can end a held finger's edit, or save it, before the beat.
    enum Ending: String, CaseIterable {
        case rests
        case sheetCloses
        case leavesFront
        case anotherRulerMoves
        case switchesWorkout
        case starts
        case logsASet
    }

    @Test("Whatever ends a held edit saves its last step first", arguments: Ending.allCases)
    func endingSaves(_ ending: Ending) async throws {
        let (session, workout) = try await benchSession()
        let row = workout.exercises[0]
        if ending == .logsASet {
            session.start(on: workout.id)
        }
        session.holdSaves(true)
        for weight in [60.0, 60.5, 61] {
            session.save(Self.weighing(workout, weight))
        }
        switch ending {
        case .rests: session.holdSaves(false)
        case .sheetCloses: session.closeRowSheet()
        case .leavesFront: session.saveHeld()
        case .anotherRulerMoves: session.holdSaves(true)
        case .switchesWorkout: await session.startNew()
        case .starts: session.start(on: workout.id)
        case .logsASet: session.log(PlannedSet(row: row.id, round: 1, side: nil))
        }
        await session.writesLanded()
        #expect(try await storedWeight(workout.id) == 61, "\(ending.rawValue)")
        session.holdSaves(false)
    }

    @Test(
        "While a flick coasts, leaving the front or closing its sheet keeps the landing saved",
        arguments: [Ending.leavesFront, .sheetCloses],
    )
    func coastKeepsLanding(_ ending: Ending) async throws {
        let (session, workout) = try await benchSession()
        let before = try saves()
        session.holdSaves(true)
        session.saveLanding(Self.weighing(workout, 70))
        await ticks(session, workout, [55, 55.5])
        if ending == .leavesFront {
            session.saveHeld()
        } else {
            session.closeRowSheet()
        }
        await ticks(session, workout, [56, 70])
        session.holdSaves(false)
        await session.writesLanded()
        #expect(try await storedWeight(workout.id) == 70)
        #expect(try saves() - before == 1)
    }

    @Test("A change made with nothing moving saves at once")
    func loneChangeSaves() async throws {
        let (session, workout) = try await benchSession()
        let before = try saves()
        session.save(Self.weighing(workout, 60))
        await session.writesLanded()
        #expect(try saves() - before == 1)
        #expect(try await storedWeight(workout.id) == 60)
    }

    @Test(
        """
        While a workout runs, every step of a moving edit still reaches the Watch and the Live \
        Activity at once
        """,
    )
    func heldEditStillFollowed() async throws {
        let (session, workout) = try await benchSession()
        session.start(on: workout.id)
        let inProgress = session.workoutSession
        var heard: [AppSession.WorkoutSessionWrite?] = []
        session.onWorkoutChange.append { heard.append($0) }
        session.holdSaves(true)
        for weight in [60.0, 60.5, 61] {
            session.save(Self.weighing(workout, weight))
            #expect(session.live?.workout.exercises[0].plan.weight?.amount == weight)
        }
        #expect(heard.count == 3)
        #expect(heard.compactMap(\.self).isEmpty)
        #expect(session.workoutSession == inProgress)
        // The clock's events don't end the edit: still held after them.
        session.send(.timePassed)
        await session.writesLanded()
        #expect(try await storedWeight(workout.id) == workout.exercises[0].plan.weight?.amount)
        session.holdSaves(false)
    }
}
