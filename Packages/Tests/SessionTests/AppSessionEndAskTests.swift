import Foundation
import SwiftData
import Testing
@testable import Session
@testable import WorkoutStore

/// End's dialog on the phone: what its tap, its answer, and backing out of it store.
@Suite("End's dialog, stored")
struct AppSessionEndAskTests {
    /// The changes sent to the store.
    private final class Writes {
        var count = 0
    }

    private let container: ModelContainer
    private let session: AppSession
    private let writes = Writes()
    private static let start = Date(timeIntervalSinceReferenceDate: 820_000_000)

    private static let workout: Workout = {
        // A timed stretch, which rests none unless told to.
        let circles = Exercise.builtIn.filter { $0.id == "backward-arm-circles" }[0]
        var row = WorkoutExercise(exercise: circles, weightUnit: .pounds)
        row.plan.sets = 2
        row.plan.target = .time(seconds: 30)
        return Workout(name: "Push", exercises: [row])
    }()

    init() throws {
        container = try WorkoutStoreContainer.make(mode: .inMemory, schema: Store.schema)
        session = AppSession(
            workout: Self.workout,
            store: Store(modelContainer: container),
            namer: .muscleGroupsOnly,
        )
    }

    private static func at(_ seconds: Double) -> Date {
        start.addingTimeInterval(seconds)
    }

    /// Started at zero, its first set's count from 6 on the clock, each write counted from here.
    private func begin() {
        session.start(on: Self.workout.id, at: Self.at(0))
        session.landOnFirstSet(at: Self.at(0))
        session.onWorkoutChange.append { _ in writes.count += 1 }
    }

    @Test("End's tap pauses once, and backing out resumes once; asked again, nothing more")
    func pausesAndResumesOnce() {
        session.askToEnd(at: Self.at(5))
        #expect(session.endAsk == nil, "Asked with no workout")
        begin()
        session.askToEnd(at: Self.at(10))
        session.askToEnd(at: Self.at(12))
        #expect(session.workoutSession?.pausedAt == Self.at(10))
        #expect(writes.count == 1)
        session.keepGoing(at: Self.at(20))
        session.keepGoing(at: Self.at(25))
        #expect(session.workoutSession?.pauses == [DateInterval(
            start: Self.at(10),
            end: Self.at(20),
        )])
        #expect(session.workoutSession?.isPaused == false)
        #expect(writes.count == 2)
    }

    @Test("Finish from the dialog is in Log as of End's tap, and the dialog going stores nothing")
    func finishAtTap() async throws {
        await session.refreshLog()
        begin()
        let begun = try #require(session.workoutSession?.count?.startClock)
        let clock = try #require(session.workoutSession?.clockStart)
        let tap = clock.addingTimeInterval(begun + 12)
        session.askToEnd(at: tap)
        session.finish(at: session.finishDate(at: tap + 10))
        #expect(writes.count == 2)
        session.keepGoing(at: tap + 10)
        #expect(writes.count == 2)
        let finished = try #require(session.log?.workoutSessions.last)
        #expect(finished.endedAt == tap)
        #expect(finished.pauses.isEmpty)
        #expect(finished.sets.map(\.numbers.target) == [.time(seconds: 12)])
        // The next workout's Finish is its own.
        #expect(session.finishDate(at: tap + 99) == tap + 99)
    }

    @Test("Discard from the dialog keeps nothing, and the dialog going stores nothing")
    func discardFromDialog() {
        begin()
        session.askToEnd(at: Self.at(10))
        session.discard()
        session.keepGoing(at: Self.at(20))
        #expect(session.workoutSession == nil)
        #expect(writes.count == 2)
    }

    @Test("Killed with the dialog open, the workout comes back paused at the tap; Continue runs on")
    func killedWhileAsking() async throws {
        begin()
        session.askToEnd(at: Self.at(10))
        let asked = try #require(session.workoutSession)
        await session.writesLanded()

        let store = Store(modelContainer: container)
        let launch = try await store.launch(weightUnit: .pounds)
        let relaunched = try AppSession(
            workout: #require(launch.workout),
            workoutSession: launch.workoutSession,
            store: store,
            namer: .muscleGroupsOnly,
        )
        #expect(relaunched.workoutSession?.pausedAt == Self.at(10))
        relaunched.togglePause(at: Self.at(500))
        let on = try #require(relaunched.workoutSession)
        #expect(on.clock(at: Self.at(500)) == asked.clock(at: Self.at(10)))
    }
}
