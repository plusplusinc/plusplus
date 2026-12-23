import Foundation
import Health
import SwiftData
import Synchronization
import Testing
@testable import Session
@testable import WorkoutStore

/// The phone tells the Watch an action is applied only once the workout session holding it is
/// stored: a phone app killed before that write lands has the Watch send it again.
@MainActor
@Suite("Phone link, stored before confirmed")
struct PhoneLinkStoredTests {
    /// Each test's own, as the link keeps what it applied there.
    private let defaults = UserDefaults(suiteName: "PhoneLinkStoredTests.\(UUID())")!

    @Test("A Watch set whose write didn't land is confirmed by no state, and comes in again")
    func unstoredSetComesAgain() async throws {
        // A folder of its own, so its removal takes SQLite's files beside the store too.
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "PlusPlus.store")
        let workout = WatchFixture.benchWorkout
        try await Store(modelContainer: ModelContainer(
            for: Store.schema,
            configurations: ModelConfiguration(schema: Store.schema, url: url),
        )).save(workout)
        // The same file opened read-only, so every write throws, as one cut off by a kill
        // never lands.
        let readOnly = try ModelContainer(
            for: Store.schema,
            configurations: ModelConfiguration(schema: Store.schema, url: url, allowsSave: false),
        )
        let session = AppSession(
            workout: workout,
            store: Store(modelContainer: readOnly),
            namer: .muscleGroupsOnly,
        )
        let fake = PhoneLinkTests.FakeMirror()
        var link: PhoneLink? = PhoneLink(session: session, mirror: fake.mirror, defaults: defaults)
        let start = Date.now.addingTimeInterval(-30)
        session.start(on: workout.id, at: start)
        session.landOnFirstSet(at: start)
        let started = try #require(session.workoutSession)
        fake.watch.yield(.connected)
        let set = try #require(LiveWorkout(workout: workout, workoutSession: started).currentSet)
        let log = try LinkMessage(session: started.id, body: .actions([
            LinkAction(seq: 1, at: .now, action: .log(set)),
        ])).encoded()
        fake.watch.yield(.received(log))
        #expect(await eventually { session.workoutSession?.sets.count == 1 })
        await session.workoutSessionWritesLanded()
        // Let any state the log brings go out.
        try await Task.sleep(for: .seconds(PhoneLink.stateSpacing * 3))
        #expect(fake.states().allSatisfy { $0.watchSeq == 0 })

        // The app killed: relaunched on the workout session as stored, before the set.
        link = nil
        let relaunched = AppSession(
            workout: workout,
            workoutSession: started,
            store: nil,
            namer: .muscleGroupsOnly,
        )
        let again = PhoneLinkTests.FakeMirror()
        let other = PhoneLink(session: relaunched, mirror: again.mirror, defaults: defaults)
        again.watch.yield(.connected)
        again.watch.yield(.received(log))
        #expect(await eventually { again.states().last?.watchSeq == 1 })
        #expect(relaunched.workoutSession?.sets.count == 1)
        _ = (link, other)
    }

    @Test("An end the Watch asked for before the log was read waits for the writes to land")
    func endAfterLogReadWaitsForWrites() async throws {
        let store = try Store(modelContainer: WorkoutStoreContainer.make(
            mode: .inMemory,
            schema: Store.schema,
        ))
        let session = AppSession(workout: Workout(), store: store, namer: .muscleGroupsOnly)
        let (events, watch) = AsyncStream.makeStream(of: MirrorEvent.self)
        let start = Date(timeIntervalSinceReferenceDate: 820_000_000)
        let finished = (0 ..< 30).map { index in
            WorkoutSession(
                workoutID: UUID(),
                workoutName: "Upper",
                startedAt: start.addingTimeInterval(Double(index) * 3600),
                endedAt: start.addingTimeInterval(Double(index) * 3600 + 1800),
            )
        }
        // How many of the writes had landed as the end went out.
        let landed = Mutex<Int?>(nil)
        let asked = UUID()
        let mirror = WorkoutMirror(events: events, openWatchApp: { }, send: { data in
            guard LinkMessage.decoded(from: data)?.session == asked else { return }
            let count = try await store.finishedWorkoutSessions().count
            landed.withLock { $0 = count }
        })
        let link = PhoneLink(session: session, mirror: mirror, defaults: defaults)
        try watch.yield(.received(LinkMessage(session: asked, body: .hello).encoded()))
        #expect(await eventually { link.askedBeforeLog == [asked] })
        for workoutSession in finished {
            session.workoutSessionWrites.yield(.write(.save(workoutSession)))
        }
        session.onLogRead.forEach { $0() }
        #expect(await eventually { landed.withLock { $0 } != nil })
        #expect(landed.withLock { $0 } == finished.count)
    }

    @Test(
        "A Watch set heard before a Finish whose write failed is written again when it comes again",
    )
    func failedFinishWrittenAgain() async throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "PlusPlus.store")
        let workout = WatchFixture.benchWorkout
        try await Store(modelContainer: ModelContainer(
            for: Store.schema,
            configurations: ModelConfiguration(schema: Store.schema, url: url),
        )).save(workout)
        // Read-only, so every write throws, as a write that failed.
        let readOnly = try ModelContainer(
            for: Store.schema,
            configurations: ModelConfiguration(schema: Store.schema, url: url, allowsSave: false),
        )
        let session = AppSession(
            workout: workout,
            store: Store(modelContainer: readOnly),
            namer: .muscleGroupsOnly,
        )
        let fake = PhoneLinkTests.FakeMirror()
        let link = PhoneLink(session: session, mirror: fake.mirror, defaults: defaults)
        let start = Date.now.addingTimeInterval(-30)
        session.start(on: workout.id, at: start)
        session.landOnFirstSet(at: start)
        let started = try #require(session.workoutSession)
        fake.watch.yield(.connected)
        let set = try #require(LiveWorkout(workout: workout, workoutSession: started).currentSet)
        let log = try LinkMessage(session: started.id, body: .actions([
            LinkAction(seq: 1, at: .now, action: .log(set)),
        ])).encoded()
        fake.watch.yield(.received(log))
        #expect(await eventually { session.workoutSession?.sets.count == 1 })
        session.finish(at: .now)
        await session.writesLanded()
        let tries = session.finishes

        // The Watch, told of none, sends it again: the phone writes the workout again.
        fake.watch.yield(.received(log))
        #expect(await eventually { session.finishes > tries })
        _ = link
    }
}
