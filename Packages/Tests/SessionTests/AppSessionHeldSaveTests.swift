import Foundation
import SwiftData
import Testing
@testable import Session
@testable import WorkoutStore

/// A moving edit, as a ruler dragged or coasting, saves its newest step once each
/// `heldSaveInterval` and its last at rest, rather than every step; whatever ends it sooner
/// saves what is held at once. Saves are counted as the store's history transactions, each a
/// change CloudKit would send. The beat runs on a `StepClock`.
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

    /// The stored workout, read without opening it, which stores when it was opened: a save of
    /// its own.
    private func stored(_ id: Workout.ID) async throws -> Workout? {
        try await relaunch().workoutsByRecency(weightUnit: .pounds).first { $0.id == id }
    }

    private func storedWeight(_ id: Workout.ID) async throws -> Double? {
        try await stored(id)?.exercises.first?.plan.weight?.amount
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

    @Test("A flick saves its newest step once a beat and its last at rest, not every tick")
    func flickSavesOnABeat() async throws {
        let (session, workout) = try await benchSession()
        let before = try saves()
        let flick = (0 ..< 40).map { 50 + Double($0) / 2 }
        session.holdSaves(true)
        // A beat about every 18 frames, as 300 ms is at 60 frames a second.
        for (index, weight) in flick.enumerated() {
            await ticks(session, workout, [weight])
            if index % 18 == 17 {
                await beat(session)
            }
        }
        session.holdSaves(false)
        await session.writesLanded()
        let landed = try saves() - before
        #expect(landed == 3, "\(landed) saves")
        #expect(try await storedWeight(workout.id) == flick.last)
    }

    @Test("A beat saves only the newest step, and a beat or a rest with nothing new saves nothing")
    func beatSavesNewest() async throws {
        let (session, workout) = try await benchSession()
        let before = try saves()
        session.holdSaves(true)
        await ticks(session, workout, [50, 50.5, 51])
        #expect(try saves() == before)
        await beat(session)
        #expect(try await storedWeight(workout.id) == 51)
        await beat(session)
        #expect(try saves() - before == 1)
        session.holdSaves(false)
        await session.writesLanded()
        #expect(try saves() - before == 1)
    }

    @Test("A − / + tap made while a ruler moves saves within one beat")
    func tapDuringMoveSavesOnBeat() async throws {
        let (session, workout) = try await benchSession()
        session.holdSaves(true)
        await ticks(session, workout, [60])
        session.save(Self.weighing(workout, 65))
        await beat(session)
        #expect(try await storedWeight(workout.id) == 65)
        session.holdSaves(false)
    }

    /// What can end a moving edit's hold, or save it, before the beat.
    enum Ending: String, CaseIterable {
        case rests
        case sheetCloses
        case leavesFront
        case anotherRulerMoves
        case switchesWorkout
        case starts
        case logsASet
    }

    @Test("Whatever ends a moving edit saves its last step at once", arguments: Ending.allCases)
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

    @Test("Leaving the front lands a moving edit's held step and the week plan's change")
    func leavingLandsHeldAndWeek() async throws {
        let (session, workout) = try await benchSession()
        session.holdSaves(true)
        for weight in [60.0, 60.5, 61] {
            session.save(Self.weighing(workout, weight))
        }
        session.toggleTrainingDay(2)
        await session.landWritesForLeaving()
        #expect(try await storedWeight(workout.id) == 61)
        #expect(try await relaunch().weekPlan().trainingDays == [2])
        session.holdSaves(false)
    }

    @Test("A finger lifting saves the step under it at once, and the coast still saves on the beat")
    func liftSavesAndCoastHolds() async throws {
        let (session, workout) = try await benchSession()
        let before = try saves()
        session.holdSaves(true)
        await ticks(session, workout, [60, 60.5, 61])
        // The lift, as `RulerMotion.coasting` calls it.
        session.saveHeld()
        await session.writesLanded()
        #expect(try await storedWeight(workout.id) == 61)
        #expect(try saves() - before == 1)
        // The coast's ticks are still held until the beat.
        await ticks(session, workout, [61.5, 62])
        #expect(try await storedWeight(workout.id) == 61)
        await beat(session)
        #expect(try await storedWeight(workout.id) == 62)
        session.holdSaves(false)
        await session.writesLanded()
        #expect(try saves() - before == 2)
    }

    @Test("A switch mid-move saves the workout left, and its later rest writes nothing")
    func switchMidMove() async throws {
        let (session, workout) = try await benchSession()
        session.holdSaves(true)
        await ticks(session, workout, [60, 61])
        await session.startNew()
        let before = try saves()
        session.holdSaves(false)
        await session.writesLanded()
        #expect(try saves() == before)
        #expect(try await storedWeight(workout.id) == 61)
        #expect(session.current.isEmpty)
    }

    @Test("A workout deleted mid-move stays deleted, even with a step held as it went")
    func deleteMidMove() async throws {
        let (session, workout) = try await benchSession()
        session.holdSaves(true)
        await ticks(session, workout, [60])
        let deleting = Task { await session.delete(workout.id) }
        // The delete is landing the last saves; a step arrives then, and is held.
        await Task.yield()
        session.save(Self.weighing(workout, 61))
        await deleting.value
        session.holdSaves(false)
        await session.writesLanded()
        #expect(try await stored(workout.id) == nil)
    }

    @Test("A save that isn't an edit, over one that is and isn't stored yet, stays that edit")
    func editOvertaken() async throws {
        let (session, workout) = try await benchSession()
        func save(_ weight: Double, isEdit: Bool, at: Date) -> AppSession.WorkoutSave {
            AppSession.WorkoutSave(
                workout: Self.weighing(workout, weight),
                lastNumbers: [:],
                keepsEmpty: false,
                isEdit: isEdit,
                at: at,
            )
        }
        let edited = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let chosen = save(60, isEdit: false, at: edited + 60)
        let over = chosen.over(save(55, isEdit: true, at: edited))
        #expect(over.isEdit)
        #expect(over.at == edited)
        #expect(over.workout == chosen.workout)
        #expect(!chosen.over(nil).isEdit)

        session.holdSaves(true)
        session.queueSave(save(55, isEdit: true, at: edited))
        session.queueSave(chosen)
        #expect(session.heldSave?.isEdit == true)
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
