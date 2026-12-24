import Foundation
import Synchronization
import Testing
@testable import Session
@testable import WorkoutStore

/// The list Workouts and Routine draw under a pushed workout: held as the push left it, so an
/// edit there redraws neither, and the list as it is now by whatever way the workout leaves.
@Suite("The list under a pushed workout")
struct AppSessionHeldListTests {
    private let store: Store
    private let lower = Workout(name: "Lower")
    private let upper = Workout(name: "Upper")

    init() async throws {
        let container = try WorkoutStoreContainer.make(mode: .inMemory, schema: Store.schema)
        store = Store(modelContainer: container)
        try await store.save(lower, at: Date(timeIntervalSinceReferenceDate: 1))
        try await store.save(upper, at: Date(timeIntervalSinceReferenceDate: 2))
    }

    /// A session with Lower pushed onto `place`'s list, and the list as the push left it.
    private func pushed(onto place: AppSession.Showing) async -> (AppSession, held: [Workout]) {
        let session = AppSession(workout: Workout(), store: store, namer: .muscleGroupsOnly)
        let isWeek = place == .week
        if isWeek {
            session.showWeek()
        } else {
            session.showWorkouts()
        }
        await session.refreshRecent(weightUnit: .pounds)
        await session.open(
            lower.id,
            weightUnit: .pounds,
            pushing: isWeek ? .weekWorkout : .pushedWorkout,
        )
        return (session, session.listed)
    }

    private func names(_ workouts: [Workout]) -> [String] {
        workouts.map(\.name)
    }

    @Test(
        "While a workout is pushed, an edit to it leaves the list under it as it was, unredrawn",
        arguments: [AppSession.Showing.workouts, .week],
    )
    func heldWhilePushed(place: AppSession.Showing) async {
        let (session, held) = await pushed(onto: place)
        let redraws = Mutex(0)
        withObservationTracking {
            _ = session.listed(heldWhilePushed: held)
        } onChange: {
            redraws.withLock { $0 += 1 }
        }
        var renamed = session.current
        renamed.name = "Zzz legs"
        session.save(renamed)
        #expect(redraws.withLock { $0 } == 0)
        #expect(names(session.listed(heldWhilePushed: held)) == ["Lower", "Upper"])
    }

    /// Each way a pushed workout leaves the screen it was pushed onto.
    enum Way: CaseIterable, CustomTestStringConvertible {
        case back
        case drawerToWorkouts
        case drawerToRoutine
        case toLog
        case deleted

        var testDescription: String {
            switch self {
            case .back: "the back button or a back swipe"
            case .drawerToWorkouts: "the drawer's Workouts"
            case .drawerToRoutine: "the drawer's Routine"
            case .toLog: "Log, where a finish lands"
            case .deleted: "the workout deleted"
            }
        }

        func leave(_ session: AppSession) async {
            switch self {
            case .back: session.popWorkout()
            case .drawerToWorkouts: session.showWorkouts()
            case .drawerToRoutine: session.showWeek()
            case .toLog: session.showLog()
            case .deleted: await session.delete(session.current.id)
            }
        }
    }

    @Test(
        "However the workout leaves, the list is as it is now, the edit made under it included",
        arguments: [AppSession.Showing.workouts, .week],
        Way.allCases,
    )
    func liveOnceLeft(place: AppSession.Showing, way: Way) async {
        let (session, held) = await pushed(onto: place)
        var renamed = session.current
        renamed.name = "Zzz legs"
        session.save(renamed)
        await way.leave(session)
        #expect(!session.screen.isPushed)
        #expect(session.listed(heldWhilePushed: held) == session.listed)
        #expect(names(session.listed(heldWhilePushed: held))
            == (way == .deleted ? ["Upper"] : ["Upper", "Zzz legs"]))
    }
}
