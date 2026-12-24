import Foundation
import SwiftData
import Testing
@testable import Session
@testable import WorkoutStore

/// A change of the app's unit, or of one piece of equipment's, reaching what the session has
/// open and listed, and leaving what is stored as it was. A relaunch is a second store over the
/// same container.
@Suite("Workout session weight units")
struct AppSessionWeightUnitTests {
    private let container: ModelContainer

    init() throws {
        container = try WorkoutStoreContainer.make(mode: .inMemory, schema: Store.schema)
    }

    private func relaunch() -> Store {
        Store(modelContainer: container)
    }

    /// Open, in pounds, on bench press at 135 lb and goblet squat at 45, saved as another
    /// workout is.
    private func open() async throws -> AppSession {
        let store = relaunch()
        let list = try await store.exercises(weightUnit: .pounds)
        let rows = try [("barbell-bench-press", 135.0), ("goblet-squat", 45)].map { id, amount in
            var row = try WorkoutExercise(
                exercise: #require(list.exercise(id: id)),
                weightUnit: .pounds,
            )
            row.plan.weight = Weight(amount, .pounds)
            return row
        }
        let workout = Workout(name: "Open", exercises: rows)
        try await store.save(workout, at: Date(timeIntervalSinceReferenceDate: 2))
        let other = Workout(name: "Other", exercises: [WorkoutExercise(
            exercise: rows[0].exercise,
            plan: rows[0].plan,
        )])
        try await store.save(other, at: Date(timeIntervalSinceReferenceDate: 1))
        let session = AppSession(
            workout: workout,
            exercises: list,
            store: store,
            namer: .muscleGroupsOnly,
        )
        await session.refreshRecent(weightUnit: .pounds)
        return session
    }

    private func shown(_ workout: Workout?) -> [String] {
        workout?.exercises.map {
            $0.value(of: .weight, locale: Locale(identifier: "en_US"))
                .replacing("\u{a0}", with: " ")
        } ?? []
    }

    /// The weights as the store has them, whatever unit they read in.
    private func stored() throws -> Set<String> {
        let rows = try ModelContext(container).fetch(FetchDescriptor<StoredWorkoutExercise>())
        return Set(rows.map { "\($0.weight ?? 0) \($0.weightUnit ?? "")" })
    }

    @Test("The app's unit changed reaches the open workout, the saved ones, and an add; none moves")
    func appUnit() async throws {
        let session = try await open()
        await session.useWeightUnit(.kilograms)
        #expect(shown(session.current) == ["61.2 kg", "20.4 kg"])
        #expect(shown(session.listed.first { $0.name == "Other" }) == ["61.2 kg"])
        let curl = try #require(session.exercises.all.first { $0.name == "Biceps curl" })
        #expect(session.newRow(of: curl, weightUnit: .kilograms).plan.weight?.unit == .kilograms)
        await session.writesLanded()
        #expect(try stored() == ["135.0 lb", "45.0 lb"])

        await session.useWeightUnit(.pounds)
        #expect(shown(session.current) == ["135 lb", "45 lb"])
    }

    @Test("A change of the app's unit is no edit: the workout keeps when it was last edited")
    func noEdit() async throws {
        let session = try await open()
        let edited = {
            try ModelContext(container).fetch(FetchDescriptor<StoredWorkout>())
                .map(\.editedAt).sorted()
        }
        let before = try edited()
        session.launchPick = (session.current.id, .now)
        await session.useWeightUnit(.kilograms)
        await session.writesLanded()
        #expect(try edited() == before)
        #expect(session.launchPick != nil)
    }

    @Test("With no store open, the workout still reads in the unit chosen")
    func noStore() async throws {
        let bench = try #require(Exercise.builtIn(id: "barbell-bench-press"))
        let row = WorkoutExercise(exercise: bench, weightUnit: .pounds)
        let session = AppSession(
            workout: Workout(exercises: [row]),
            store: nil,
            namer: .muscleGroupsOnly,
        )
        await session.useWeightUnit(.kilograms)
        #expect(shown(session.current) == ["20.4 kg"])
    }

    @Test("Two choices one after the other end on the last")
    func inTurn() async throws {
        let session = try await open()
        let first = Task { await session.useWeightUnit(.kilograms) }
        let second = Task { await session.useWeightUnit(.pounds) }
        await first.value
        await second.value
        #expect(session.exercises.equipment.appWeightUnit == .pounds)
        #expect(shown(session.current) == ["135 lb", "45 lb"])
    }

    @Test("A kettlebell set to kilograms reads so alone, through a relaunch, until cleared")
    func builtInUnit() async throws {
        let session = try await open()
        await session.setWeightUnit(.kilograms, ofBuiltIn: .kettlebell, weightUnit: .pounds)
        #expect(shown(session.current) == ["135 lb", "20.4 kg"])
        await session.useWeightUnit(.kilograms)
        await session.useWeightUnit(.pounds)
        #expect(shown(session.current) == ["135 lb", "20.4 kg"])
        await session.writesLanded()
        let launched = try await relaunch().launch(weightUnit: .pounds).workout
        #expect(shown(launched) == ["135 lb", "20.4 kg"])

        await session.setWeightUnit(nil, ofBuiltIn: .kettlebell, weightUnit: .pounds)
        #expect(shown(session.current) == ["135 lb", "45 lb"])
        #expect(try stored() == ["135.0 lb", "45.0 lb"])
    }

    @Test("A piece of someone's own takes a unit as it is made, and as it is edited")
    func ownPiece() async throws {
        let session = try await open()
        let made = await session.createEquipment(
            named: "Sandbag",
            property: .weight,
            ownUnit: .kilograms,
        )
        let sandbag = try #require(made)
        #expect(session.exercises.equipment.ownWeightUnit(of: sandbag) == .kilograms)
        await session.editEquipment(
            sandbag,
            name: "Sandbag",
            property: .weight,
            ownUnit: .pounds,
            weightUnit: .pounds,
        )
        #expect(session.exercises.equipment.ownWeightUnit(of: sandbag) == .pounds)
        let stored = try await relaunch().exercises().equipment
        #expect(stored.ownWeightUnit(of: sandbag) == .pounds)
    }

    @Test("A workout under way keeps its logged set through a change of unit, read in the new one")
    func underWay() async throws {
        let session = try await open()
        session.send(.start(session.current.id))
        session.send(.startLanded)
        let set = try #require(session.live?.currentSet)
        session.send(.did(.log(set)))
        await session.useWeightUnit(.kilograms)
        #expect(session.live?.workoutSession.sets.first?.numbers.weight == Weight(135, .pounds))
        #expect(session.live?.numbers(of: set)?.weight?.unit == .kilograms)
    }
}
