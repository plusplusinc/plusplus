import Foundation
import SwiftData
import Testing
@testable import Session
@testable import WorkoutStore

/// A timed set's count in a workout launched with no scene, as in the background, and a scene
/// opened on it later.
@Suite("Workout session, launched with no scene")
struct AppSessionUnseenCountTests: StoreFixture {
    let container: ModelContainer

    init() throws {
        container = try .inMemory()
    }

    /// Relaunched on two 30 s planks with a 50 s rest: the first counted from 0 to 30, so its
    /// rest is over at 81, its 0:00 held. Not `isLogged`, the app was gone before it ran out.
    private func relaunched(isLogged: Bool = true) async throws -> AppSession {
        let workout = try Self.planks(rest: 50)
        let first = AppSession(workout: workout, store: relaunch(), namer: .muscleGroupsOnly)
        first.save(workout)
        // The set begins at 0, after its "Start in" and its hold.
        let lead = Double(LiveWorkout.startIn) + LiveWorkout.startInHold
        first.start(on: workout.id, at: Self.at(-lead))
        first.landOnFirstSet(at: Self.at(-lead))
        if isLogged {
            let row = workout.exercises[0].id
            first.log(PlannedSet(row: row, round: 1, side: nil), at: Self.at(30))
        }
        await first.writesLanded()
        let stored = try await relaunch().launch(weightUnit: .pounds).workoutSession
        return AppSession(
            workout: workout,
            workoutSession: stored,
            store: relaunch(),
            namer: .muscleGroupsOnly,
        )
    }

    @Test("""
    A rest over, just now or a while ago, begins no count: a scene opened well past where it \
    would have run out logs nothing, and opens on a fresh Start in
    """, arguments: [81.5, 100])
    func restOver(launchedAt launch: Double) async throws {
        let session = try await relaunched()
        session.catchUpUnseen(at: Self.at(launch))
        #expect(session.workoutSession?.count == nil)
        session.catchUp(at: Self.at(400))
        #expect(session.workoutSession?.sets.count == 1)
        #expect(session.live?.countStage(at: Self.at(400)) == .startIn)
    }

    @Test("A count the Watch began meanwhile is logged at its end as a scene opens")
    func watchCount() async throws {
        let session = try await relaunched()
        session.catchUpUnseen(at: Self.at(100))
        let second = try #require(session.live?.currentSet)
        session.receive(.beginCount(SetCount(set: second, startClock: 110)), at: Self.at(104))
        session.catchUp(at: Self.at(400))
        #expect(session.workoutSession?.sets.map(\.clockWhenLogged) == [30, 140])
        #expect(session.workoutSession?.sets.last?.numbers.target == .time(seconds: 30))
    }

    @Test("A count that ran out while the app was gone is logged at its end, and none begun")
    func ranOut() async throws {
        let session = try await relaunched(isLogged: false)
        session.catchUpUnseen(at: Self.at(100))
        #expect(session.workoutSession?.sets.map(\.clockWhenLogged) == [30])
        #expect(session.workoutSession?.count == nil)
    }
}
