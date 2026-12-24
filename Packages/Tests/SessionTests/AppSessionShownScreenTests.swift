import Foundation
import SwiftData
import Testing
@testable import Session
@testable import WorkoutStore

/// An edit of the open workout with a workout screen attached: the session asks the screen, as
/// the edit is stored, whether it is on its way to a set, and hands it an exercise change's edit
/// to show and store together.
@Suite("Workout session, edits with a screen attached")
struct AppSessionShownScreenTests {
    private let container: ModelContainer

    init() throws {
        container = try WorkoutStoreContainer.make(mode: .inMemory, schema: Store.schema)
    }

    /// Ten minutes ago, on a whole second: an edit is stored at the clock's now, and a workout
    /// from long before it would be left open (`LeftOpen`).
    private static let start = Date(
        timeIntervalSinceReferenceDate: (Date.now.timeIntervalSinceReferenceDate - 600).rounded(),
    )

    private static func at(_ seconds: Double) -> Date {
        start.addingTimeInterval(seconds)
    }

    /// Two 30 s planks with no rest, started and counting.
    private func counting() async throws -> (AppSession, Workout) {
        let exercise = try #require(Exercise.builtIn(id: "plank"))
        var plank = WorkoutExercise(exercise: exercise, weightUnit: .pounds)
        plank.plan.sets = 2
        plank.plan.target = .time(seconds: 30)
        plank.setRest(0)
        let workout = Workout(name: "Core", exercises: [plank])
        let store = Store(modelContainer: container)
        try await store.save(workout, at: Self.at(0))
        let session = AppSession(workout: workout, store: store, namer: .muscleGroupsOnly)
        session.start(on: workout.id, at: Self.at(0))
        session.beginCount(at: Self.at(0))
        return (session, workout)
    }

    private static func asReps(_ workout: Workout) -> Workout {
        var edited = workout
        edited.exercises[0].plan.target = .reps(10)
        return edited
    }

    @Test("""
    A save that flips the counted set's measure begins a fresh count with the screen at rest or \
    none attached, and leaves it to the landing with the screen on its way to a set
    """)
    func saveAsksTheScreenAsItStores() async throws {
        let (session, workout) = try await counting()
        let begun = try #require(session.workoutSession?.count)
        var isOnTheWay = true
        let screen = ShownScreen(id: UUID(), isOnTheWay: { isOnTheWay }, play: { _, _ in })
        session.attach(screen)

        session.save(Self.asReps(workout))
        #expect(session.workoutSession?.count == nil, "On its way, the landing begins the count")

        // The landing it was left to begins it.
        session.beginCount(at: Self.at(10))
        #expect(session.workoutSession?.count != nil)

        // Asked at each save, not once as it attached.
        isOnTheWay = false
        session.save(workout)
        let atRest = try #require(session.workoutSession?.count)
        #expect(atRest.startClock > begun.startClock)

        isOnTheWay = true
        session.detachScreen(screen.id)
        session.save(Self.asReps(workout))
        #expect(session.workoutSession?.count != nil, "No screen is not on its way")
    }

    @Test("""
    An exercise change hands its edit of the open workout to the attached screen and stores \
    nothing until the screen does, asking then whether it is on its way
    """)
    func exerciseChangeIsStoredByTheScreen() async throws {
        let (session, workout) = try await counting()
        let begun = try #require(session.workoutSession?.count)
        var isOnTheWay = true
        var shown: [Workout] = []
        var storedBeforeTheScreen: [Bool] = []
        session.attach(ShownScreen(
            id: UUID(),
            isOnTheWay: { isOnTheWay },
            show: { edited, storing in
                shown.append(edited)
                storedBeforeTheScreen.append(session.current == edited)
                #expect(session.workoutSession?.count == begun, "Not dropped before it shows")
                // The screen is at rest by the time it stores.
                isOnTheWay = false
                storing()
            },
            play: { _, _ in },
        ))
        let plank = workout.exercises[0].exercise
        var settings = plank.settings
        settings.measure = .reps
        await session.customize(plank.id, to: settings, weightUnit: .pounds)

        #expect(shown.count == 1)
        #expect(storedBeforeTheScreen == [false])
        #expect(shown.first?.exercises[0].plan.target.isTime == false)
        #expect(session.current == shown.first)
        let fresh = try #require(session.workoutSession?.count)
        #expect(fresh.startClock > begun.startClock)
    }

    @Test("An exercise change stored with the screen on its way leaves the count to the landing")
    func exerciseChangeOnTheWay() async throws {
        let (session, workout) = try await counting()
        session.attach(ShownScreen(id: UUID(), isOnTheWay: { true }, play: { _, _ in }))
        let plank = workout.exercises[0].exercise
        var settings = plank.settings
        settings.measure = .reps
        await session.customize(plank.id, to: settings, weightUnit: .pounds)
        // Stored through the screen's default, which only stores.
        #expect(session.current.exercises[0].plan.target.isTime == false)
        #expect(session.workoutSession?.count == nil)
    }
}
