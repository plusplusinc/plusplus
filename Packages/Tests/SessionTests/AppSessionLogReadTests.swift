import Foundation
import Synchronization
import Testing
@testable import Session
@testable import WorkoutStore

/// One read of the log at a time: a call while one runs waits for it rather than reading the
/// whole history again, the running one reads again for a delete or finish since it began, and
/// one that fails leaves the next call to read afresh. Each read is counted, and the first held
/// once it has read, until the test lets it go.
@MainActor
@Suite("Workout session log reads")
struct AppSessionLogReadTests {
    private let store: Store
    private let session: AppSession
    private let kept: WorkoutSession
    private let deleted: WorkoutSession

    init() async throws {
        store = try Store(modelContainer: WorkoutStoreContainer.make(
            mode: .inMemory,
            schema: Store.schema,
        ))
        let start = Date(timeIntervalSinceReferenceDate: 820_000_000)
        (kept, deleted) = [0, 1].map {
            WorkoutSession(
                workoutID: UUID(),
                workoutName: "Upper",
                startedAt: start.addingTimeInterval(Double($0) * 86400),
                endedAt: start.addingTimeInterval(Double($0) * 86400 + 3000),
            )
        }.pair
        for workoutSession in [kept, deleted] {
            try await store.save(workoutSession)
        }
        session = AppSession(workout: Workout(), store: store, namer: .muscleGroupsOnly)
    }

    /// How many times the store's log was read.
    private final class Reads: Sendable {
        private let count = Mutex(0)

        var value: Int {
            count.withLock { $0 }
        }

        func add() -> Int {
            count.withLock { count in
                count += 1
                return count
            }
        }
    }

    /// The store's read, counted, the first held once it has read, letting `hasRead` go, until
    /// `hold` lets go, and failing the first time with `failsFirst`.
    private func reader(
        counting reads: Reads,
        holding hold: Hold?,
        telling hasRead: Hold? = nil,
        failsFirst: Bool = false,
    ) -> () async throws -> [WorkoutSession] {
        { [store] in
            let read = try await store.finishedWorkoutSessions()
            if reads.add() == 1 {
                hasRead?.letGo()
                await hold?.waited()
                if failsFirst {
                    throw CancellationError()
                }
            }
            return read
        }
    }

    /// Starts `call` in a task, returning once it has run up to its first wait.
    private func started(_ call: @escaping @MainActor () async -> Void) async -> Task<Void, Never> {
        let begun = Hold()
        let task = Task {
            begun.letGo()
            await call()
        }
        await begun.waited()
        return task
    }

    @Test("A read asked for while one runs waits for it, reading the store once")
    func joinsTheRead() async {
        let reads = Reads()
        let hold = Hold()
        let load = reader(counting: reads, holding: hold)
        let first = await started { await session.refreshLog(reading: load) }
        let second = await started { await session.refreshLog(reading: load) }
        hold.letGo()
        await first.value
        await second.value
        #expect(reads.value == 1)
        #expect(session.log?.workoutSessions.count == 2)
    }

    @Test("A delete while a read runs reads again, the deleted workout gone")
    func deleteReadsAgain() async {
        let reads = Reads()
        let hold = Hold()
        let first = await started {
            await session.refreshLog(reading: reader(counting: reads, holding: hold))
        }
        let delete = await started { await session.deleteWorkoutSession(deleted.id) }
        hold.letGo()
        await first.value
        await delete.value
        #expect(reads.value == 2)
        #expect(session.log?.workoutSessions.map(\.id) == [kept.id])
    }

    @Test("A workout finished while a read runs is in the log once it lands, read again")
    func finishReadsAgain() async throws {
        let exercise = WorkoutExercise(exercise: Exercise.builtIn[0], weightUnit: .pounds)
        let workout = Workout(name: "Push", exercises: [exercise])
        let session = AppSession(workout: workout, store: store, namer: .muscleGroupsOnly)
        session.start(on: workout.id)
        let finished = try #require(session.workoutSession)
        let reads = Reads()
        let hasRead = Hold()
        let hold = Hold()
        let load = reader(counting: reads, holding: hold, telling: hasRead)
        let first = await started { await session.refreshLog(reading: load) }
        // Once the store has answered without it, so only another read can list it.
        await hasRead.waited()
        session.finish()
        hold.letGo()
        await first.value
        #expect(reads.value == 2)
        #expect(session.log?.workoutSessions.map(\.id).contains(finished.id) == true)
    }

    @Test("A delete while a read runs that fails still reads again, the deleted workout gone")
    func deleteAfterFailedRead() async {
        let reads = Reads()
        let hold = Hold()
        let first = await started {
            await session.refreshLog(reading: reader(
                counting: reads,
                holding: hold,
                failsFirst: true,
            ))
        }
        let delete = await started { await session.deleteWorkoutSession(deleted.id) }
        hold.letGo()
        await first.value
        await delete.value
        #expect(reads.value == 2)
        #expect(session.log?.workoutSessions.map(\.id) == [kept.id])
    }

    @Test("A read that fails leaves the next one to read afresh")
    func failedFreesTheNext() async {
        let reads = Reads()
        let hold = Hold()
        hold.letGo()
        let load = reader(counting: reads, holding: hold, failsFirst: true)
        await session.refreshLog(reading: load)
        #expect(session.log == nil)
        await session.refreshLog(reading: load)
        #expect(reads.value == 2)
        #expect(session.log?.workoutSessions.count == 2)
    }
}

extension Array {
    fileprivate var pair: (Element, Element) {
        (self[0], self[1])
    }
}
