import Foundation
import SwiftData
import Testing
@testable import Session
@testable import WorkoutStore

/// An edit that is still moving, as a ruler dragged or coasting, saves once, as it comes to
/// rest; whatever ends it sooner saves it first. Saves are counted as the store's history
/// transactions, each a change CloudKit would send.
@Suite("Workout session, held saves")
struct AppSessionHeldSaveTests {
    private let container: ModelContainer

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
        try await relaunch().openWorkout(id, weightUnit: .pounds)?.exercises.first?.plan.weight?
            .amount
    }

    private static let flick = (0 ..< 40).map { 50 + Double($0) / 2 }

    @Test("A flick across 40 ticks saves once, at the tick it rests on")
    func flickSavesOnce() async throws {
        let (session, workout) = try await benchSession()
        let before = try saves()
        session.holdSaves(true)
        // A tick a frame, each frame long enough for the last save to land, as on the phone.
        for weight in Self.flick {
            session.save(Self.weighing(workout, weight))
            await session.writesLanded()
        }
        session.holdSaves(false)
        await session.writesLanded()
        let landed = try saves() - before
        #expect(landed == 1, "\(landed) saves")
        #expect(try await storedWeight(workout.id) == Self.flick.last)
    }

    @Test("A held edit stays unsaved until something ends it")
    func heldStaysUnsaved() async throws {
        let (session, workout) = try await benchSession()
        let before = try saves()
        session.holdSaves(true)
        session.save(Self.weighing(workout, 60))
        await session.writesLanded()
        #expect(try saves() == before)
        #expect(session.current.exercises[0].plan.weight?.amount == 60)
    }

    /// What can end a moving edit before it rests.
    enum Ending: String, CaseIterable {
        case rests
        case sheetCloses
        case leavesFront
        case anotherRulerMoves
        case switchesWorkout
        case starts
        case logsASet
    }

    @Test("Whatever ends a moving edit saves its last step first", arguments: Ending.allCases)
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
