import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

/// Add exercise's openings, and its filter, which is the open workout's: kept from one opening
/// to the next until cleared, and none in a different workout.
@Suite("Add exercise's openings and kept filter")
struct AppSessionAddExerciseTests {
    private let store: Store
    let saved = Workout(name: "Lower")
    private let legs = ExerciseFilter(muscleGroups: [.legs])

    init() async throws {
        let container = try WorkoutStoreContainer.make(
            mode: .inMemory,
            schema: Store.schema,
        )
        store = Store(modelContainer: container)
        try await store.save(saved, at: Date(timeIntervalSinceReferenceDate: 1))
    }

    /// A session on a workout of one bench press row, with Legs chosen in Add exercise and the
    /// sheet closed by a pick.
    func sessionKeepingLegs() throws -> AppSession {
        let exercise = try #require(Exercise.builtIn(id: "barbell-bench-press"))
        let row = WorkoutExercise(exercise: exercise, weightUnit: .pounds)
        let session = AppSession(
            workout: Workout(name: "Upper", exercises: [row]),
            store: store,
            namer: .muscleGroupsOnly,
        )
        session.openAddExercise()
        session.addExerciseFilter = legs
        session.closeAddExercise()
        return session
    }

    @Test("Add exercise opened again in the same workout is a new opening on the last filter")
    func addExerciseReopensWithItsFilter() throws {
        let session = try sessionKeepingLegs()
        session.openAddExercise()
        let first = try #require(session.addExercise).id
        // A double tap, the sheet still rising.
        session.openAddExercise()
        #expect(session.addExercise?.id == first)
        session.closeAddExercise()
        session.openAddExercise()
        let second = try #require(session.addExercise)
        #expect(second.id != first, "The picker opened again would keep the last one's search")
        #expect(session.addExerciseFilter.muscleGroups == [.legs])
    }

    @Test("Another workout opened from the list starts Add exercise with no filter")
    func anotherWorkoutStartsClear() async throws {
        let session = try sessionKeepingLegs()
        session.showWorkouts()
        await session.open(saved.id, weightUnit: .pounds)
        #expect(session.current.id == saved.id)
        #expect(!session.addExerciseFilter.isOn)
    }

    @Test("A new workout starts Add exercise with no filter")
    func newWorkoutStartsClear() async throws {
        let session = try sessionKeepingLegs()
        session.showWorkouts()
        await session.startNew()
        #expect(session.current.isEmpty)
        #expect(!session.addExerciseFilter.isOn)
    }

    @Test("New over an empty open workout, which shows it as it is, starts with no filter")
    func newOverEmptyStartsClear() async {
        let session = AppSession(workout: Workout(), store: store, namer: .muscleGroupsOnly)
        let empty = session.current.id
        session.openAddExercise()
        session.addExerciseFilter = legs
        session.closeAddExercise()
        session.showWorkouts()
        await session.startNew()
        #expect(session.current.id == empty)
        #expect(!session.addExerciseFilter.isOn)
    }

    /// The Workouts list's filters: Legs, Dumbbells, and 40 minutes or more.
    private let listFilter = WorkoutFilter(
        muscleGroups: [.legs],
        equipment: [.piece(.dumbbells)],
        length: LengthRange(lower: 40, upper: nil),
    )

    @Test("New from the list's filters carries Muscle and Equipment and raises Add exercise once")
    func newFromFiltersCarriesAndRaises() async throws {
        let session = try sessionKeepingLegs()
        session.showWorkouts()
        await session.startNew(from: listFilter)
        #expect(session.current.isEmpty)
        #expect(session.addExerciseFilter == ExerciseFilter(
            muscleGroups: [.legs],
            equipment: [.piece(.dumbbells)],
        ))
        await session.takeAddExerciseOnShow(after: .zero) { false }
        #expect(session.addExercise != nil)
        session.closeAddExercise()
        await session.takeAddExerciseOnShow(after: .zero) { false }
        #expect(session.addExercise == nil, "Add exercise rises by itself once, not each arrival")
    }

    @Test("New from two muscle groups carries no Muscle, only the equipment")
    func newFromTwoGroupsCarriesNoMuscle() async {
        let session = AppSession(workout: Workout(), store: store, namer: .muscleGroupsOnly)
        session.showWorkouts()
        await session.startNew(from: WorkoutFilter(
            muscleGroups: [.chest, .back],
            equipment: [.piece(.dumbbells)],
        ))
        #expect(session.addExerciseFilter == ExerciseFilter(equipment: [.piece(.dumbbells)]))
    }

    @Test("New from Length alone carries no filter and still raises Add exercise")
    func newFromLengthAloneRaisesClear() async {
        let session = AppSession(workout: Workout(), store: store, namer: .muscleGroupsOnly)
        session.showWorkouts()
        await session.startNew(from: WorkoutFilter(length: LengthRange(lower: 40, upper: nil)))
        #expect(!session.addExerciseFilter.isOn)
        await session.takeAddExerciseOnShow(after: .zero) { false }
        #expect(session.addExercise != nil)
    }

    @Test("Plain New, the round +, raises nothing by itself")
    func plainNewRaisesNothing() async throws {
        let session = try sessionKeepingLegs()
        session.showWorkouts()
        await session.startNew()
        await session.takeAddExerciseOnShow(after: .zero) { false }
        #expect(session.addExercise == nil)
    }

    @Test("Add exercise opened by hand before the raise spends it, so it never rises twice")
    func handOpeningSpendsTheRaise() async throws {
        let session = try sessionKeepingLegs()
        session.showWorkouts()
        await session.startNew(from: listFilter)
        session.openAddExercise()
        session.closeAddExercise()
        await session.takeAddExerciseOnShow(after: .zero) { false }
        #expect(session.addExercise == nil)
    }

    @Test("Popping the new workout spends the raise and takes Add exercise with it")
    func popSpendsTheRaise() async throws {
        let session = try sessionKeepingLegs()
        session.showWorkouts()
        await session.startNew(from: listFilter)
        session.popWorkout()
        await session.takeAddExerciseOnShow(after: .zero) { false }
        #expect(session.addExercise == nil, "A raise left armed came up on the next screen")
        await session.open(session.current.id, weightUnit: .pounds)
        session.openAddExercise()
        session.popWorkout()
        #expect(session.addExercise == nil, "A sheet set as the pop ended outlived its workout")
    }

    @Test("A finger down as the wait ends, a press of Back not yet lifted, spends the raise")
    func fingerDownSpendsTheRaise() async throws {
        let session = try sessionKeepingLegs()
        session.showWorkouts()
        await session.startNew(from: listFilter)
        await session.takeAddExerciseOnShow(after: .zero) { true }
        #expect(session.screen == .pushedWorkout, "Back pops only as the finger lifts")
        #expect(session.addExercise == nil, "The sheet rose under the press and over the pop")
        await session.takeAddExerciseOnShow(after: .zero) { false }
        #expect(session.addExercise == nil, "The raise waited for the lift and rose over the list")
    }

    @Test("The screen beginning to leave spends the raise before the stack's pop arrives")
    func leavingSpendsTheRaise() async throws {
        let session = try sessionKeepingLegs()
        session.showWorkouts()
        await session.startNew(from: listFilter)
        session.leaveBeforeAddExercise()
        #expect(session.screen == .pushedWorkout)
        await session.takeAddExerciseOnShow(after: .zero) { false }
        #expect(session.addExercise == nil, "A wait ending as the pop began raised the sheet")
    }

    @Test("Another workout shown after New from the filters drops the filter and the raise")
    func anotherWorkoutDropsTheRaise() async throws {
        let session = try sessionKeepingLegs()
        session.showWorkouts()
        await session.startNew(from: listFilter)
        session.popWorkout()
        await session.open(saved.id, weightUnit: .pounds)
        await session.takeAddExerciseOnShow(after: .zero) { false }
        #expect(session.addExercise == nil)
        #expect(!session.addExerciseFilter.isOn)
    }

    @Test("Deleting the open workout drops its Add exercise filter")
    func deletingOpenDropsFilter() async throws {
        let session = try sessionKeepingLegs()
        await session.delete(session.current.id)
        #expect(!session.addExerciseFilter.isOn)
    }

    @Test("The same workout, popped to the list and opened again, keeps its Add exercise filter")
    func sameWorkoutKeepsFilter() async throws {
        let session = try sessionKeepingLegs()
        session.showWorkouts()
        await session.open(session.current.id, weightUnit: .pounds)
        session.popWorkout()
        await session.open(session.current.id, weightUnit: .pounds)
        #expect(session.addExerciseFilter.muscleGroups == [.legs])
    }

    @Test("A created piece lists at once, renames as Create names, and deletes leaving no trace")
    func ownEquipment() async throws {
        let session = try sessionKeepingLegs()
        let blocks = try #require(await session.createEquipment(named: "blocks"))
        #expect(session.exercises.equipment.name(of: blocks) == "Blocks")
        #expect(await session.createEquipment(named: "BLOCKS") == nil)
        // Bench press checks it, as the form saves it.
        let bench = try #require(Exercise.builtIn(id: "barbell-bench-press"))
        var settings = bench.settings
        settings.equipment.insert(blocks)
        await session.customize(bench.id, to: settings, weightUnit: .pounds)
        #expect(session.exercises.exercise(id: bench.id)?.equipment.contains(blocks) == true)
        session.addExerciseFilter.equipment = [.piece(blocks), .piece(.bench)]

        await session.editEquipment(
            blocks,
            name: " yoga blocks",
            property: .weight,
            weightUnit: .pounds,
        )
        #expect(session.exercises.equipment.name(of: blocks) == "Yoga blocks")
        let stored = try await store.exercises().equipment.created(blocks)
        #expect(stored?.name == "Yoga blocks")
        #expect(stored?.property == .weight)

        #expect(await session.deleteEquipment(blocks, weightUnit: .pounds))
        #expect(!session.exercises.equipment.contains(blocks))
        #expect(session.exercises.exercise(id: bench.id)?.equipment == bench.equipment)
        #expect(session.addExerciseFilter.equipment == [.piece(.bench)])
        #expect(try await store.exercises().exercises(using: blocks).isEmpty)
    }

    @Test("A piece deleted just before its edit stays deleted")
    func editAfterDeleteStoresNothing() async throws {
        let session = try sessionKeepingLegs()
        let blocks = try #require(await session.createEquipment(named: "Blocks"))
        // The main actor runs these in order: the edit is called while the delete is under way.
        let delete = Task { await session.deleteEquipment(blocks, weightUnit: .pounds) }
        let edit = Task {
            await session.editEquipment(
                blocks,
                name: "Yoga blocks",
                property: .weight,
                weightUnit: .pounds,
            )
        }
        _ = await delete.value
        await edit.value
        #expect(!session.exercises.equipment.contains(blocks))
        #expect(try await store.exercises().equipment.created(blocks) == nil)
    }

    @Test("A rename to a built-in's name, another piece's, or nothing leaves the piece's name")
    func renameRefusesATakenName() async throws {
        let session = try sessionKeepingLegs()
        let blocks = try #require(await session.createEquipment(named: "Blocks"))
        let dowel = try #require(await session.createEquipment(named: "Dowel"))

        for name in ["bench", " BLOCKS ", "  "] {
            await session.editEquipment(dowel, name: name, property: .weight, weightUnit: .pounds)
        }
        #expect(session.exercises.equipment.created(dowel)?.property == nil)
        #expect(session.exercises.equipment.name(of: dowel) == "Dowel")
        #expect(session.exercises.equipment.name(of: blocks) == "Blocks")
        let stored = try await store.exercises().equipment
        #expect(stored.name(of: dowel) == "Dowel")
        #expect(stored.name(of: blocks) == "Blocks")
        #expect(stored.name(of: .bench) == "Bench")
    }
}
