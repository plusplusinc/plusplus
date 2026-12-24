import Testing
@testable import Session
@testable import WorkoutStore

/// A muscle group's screen pushed on Log from its Balance row, and a workout pushed over it.
extension AppSessionScreenTests {
    private var core: AppSession.GroupPage {
        AppSession.GroupPage(.core)
    }

    private var plank: AppSession.GroupPage {
        AppSession.GroupPage(.core, exercise: "plank")
    }

    @Test("A workout opened from a muscle group goes back to it, deleted or not, then to Log")
    func openFromGroup() async {
        let session = session()
        session.showLog()
        session.openGroup(core)
        #expect(session.screen == .group(core))
        #expect(session.screen.isPushed)
        #expect(session.showing == .log)
        await session.open(saved.id, weightUnit: .pounds, pushing: .groupWorkout(core))
        #expect(session.screen.isPushed)
        #expect(session.current.id == saved.id)
        session.popWorkout()
        #expect(session.screen == .group(core))
        await session.open(saved.id, weightUnit: .pounds, pushing: .groupWorkout(core))
        await session.delete(saved.id)
        #expect(session.screen == .group(core))
        session.popGroup()
        #expect(session.screen == .log)
    }

    @Test("Back past a workout to Log at once, from the back button's menu, goes to Log")
    func popBothAtOnce() async {
        let session = session()
        session.showLog()
        session.openGroup(core)
        await session.open(saved.id, weightUnit: .pounds, pushing: .groupWorkout(core))
        session.popGroup()
        #expect(session.screen == .log)
    }

    @Test("A group's screen lists what is saved, held only while a workout is pushed over it")
    func listHeldUnderWorkout() async {
        let session = session()
        session.showLog()
        session.openGroup(core)
        #expect(session.listed(heldWhilePushed: []) == session.listed)
        await session.open(saved.id, weightUnit: .pounds, pushing: .groupWorkout(core))
        #expect(session.listed(heldWhilePushed: []).isEmpty)
    }

    @Test("A workout made from a muscle group is pushed over it, Add exercise coming up on it")
    func createFromGroup() async {
        let session = session()
        session.showLog()
        session.openGroup(core)
        await session.startNew(
            from: WorkoutFilter(muscleGroups: [.core]),
            pushing: .groupWorkout(core),
        )
        #expect(session.screen == .groupWorkout(core))
        #expect(session.current.isEmpty)
        await session.takeAddExerciseOnShow(after: .zero) { false }
        #expect(session.addExercise != nil)
        #expect(session.addExerciseFilter.muscleGroups == [.core])
        session.popWorkout()
        #expect(session.screen == .group(core))
    }

    @Test("A workout picked to add to opens with Add exercise on the group, the open one too")
    func addToSaved() async {
        let session = session()
        session.showLog()
        session.openGroup(core)
        for _ in 0 ..< 2 {
            await session.open(
                saved.id,
                weightUnit: .pounds,
                pushing: .groupWorkout(core),
                adding: .from(ExerciseFilter(muscleGroups: [.core])),
            )
            #expect(session.current.id == saved.id)
            await session.takeAddExerciseOnShow(after: .zero) { false }
            #expect(session.addExercise != nil)
            #expect(session.addExerciseFilter.muscleGroups == [.core])
            session.popWorkout()
            #expect(session.addExercise == nil)
        }
    }

    @Test("Back from a workout over an exercise goes to the exercise, its group, then Log")
    func backThroughExercise() async {
        let session = session()
        session.showLog()
        session.openGroup(core)
        session.openGroup(plank)
        #expect(session.screen.isPushed)
        await session.open(saved.id, weightUnit: .pounds, pushing: .groupWorkout(plank))
        session.popWorkout()
        #expect(session.screen == .group(plank))
        session.popGroupExercise()
        #expect(session.screen == .group(core))
        session.popGroupExercise()
        #expect(session.screen == .group(core), "With no exercise over it, the group stays")
        session.openGroup(plank)
        session.popGroup()
        #expect(session.screen == .log)
    }

    @Test("Back to an exercise deleted from the workout over it goes to its group")
    func backToDeletedExercise() async {
        let session = session()
        session.showLog()
        let gone = AppSession.GroupPage(.core, exercise: "gone")
        await session.open(saved.id, weightUnit: .pounds, pushing: .groupWorkout(gone))
        session.popWorkout()
        #expect(session.screen == .group(core))
    }

    @Test("An exercise picked for a workout is the screen's to add once it has arrived, once")
    func addPickedExercise() async throws {
        let session = session()
        let exercise = try #require(Exercise.builtIn(id: "plank"))
        await session.open(
            saved.id,
            weightUnit: .pounds,
            pushing: .groupWorkout(plank),
            adding: .exercise(exercise),
        )
        let picked = await session.takeAddExerciseOnShow(after: .zero) { true }
        #expect(picked?.id == "plank", "A finger down holds back Add exercise, not a pick")
        #expect(session.addExercise == nil)
        #expect(await session.takeAddExerciseOnShow(after: .zero) { false } == nil)
        session.popWorkout()
        #expect(session.current.exercises.isEmpty, "The screen's add is the only one")
    }

    @Test("Back before the workout has arrived still adds the exercise picked, and saves it")
    func leavingAddsPickedExercise() async throws {
        let session = session()
        let exercise = try #require(Exercise.builtIn(id: "plank"))
        await session.open(
            saved.id,
            weightUnit: .pounds,
            pushing: .groupWorkout(plank),
            adding: .exercise(exercise),
        )
        session.leaveBeforeAddExercise()
        session.popWorkout()
        #expect(session.current.exercises.map(\.exercise.id) == ["plank"])
        await session.writesLanded()
        let stored = try await store.workoutsByRecency(weightUnit: .pounds)
            .first { $0.id == saved.id }
        #expect(stored?.exercises.map(\.exercise.id) == ["plank"])
    }

    @Test("Add exercise opened by hand before the workout has arrived keeps the exercise picked")
    func openingAddExerciseKeepsPick() async throws {
        let session = session()
        let exercise = try #require(Exercise.builtIn(id: "plank"))
        await session.open(
            saved.id,
            weightUnit: .pounds,
            pushing: .groupWorkout(plank),
            adding: .exercise(exercise),
        )
        session.openAddExercise()
        #expect(session.addExercise != nil)
        #expect(session.current.exercises.map(\.exercise.id) == ["plank"])
        #expect(await session.takeAddExerciseOnShow(after: .zero) { false } == nil)
    }

    @Test("A workout finished over a group's screen comes to a fresh Log; a plain back keeps it")
    func finishOverGroup() async throws {
        let (session, _) = try sessionWithRow()
        session.showLog()
        session.openGroup(core)
        let id = session.current.id
        await session.open(id, weightUnit: .pounds, pushing: .groupWorkout(core))
        session.popGroup()
        #expect(session.logArrivals == 0)
        session.openGroup(core)
        await session.open(id, weightUnit: .pounds, pushing: .groupWorkout(core))
        session.start(on: id)
        session.popGroup()
        #expect(session.screen == .groupWorkout(core), "Nothing leaves a workout in progress")
        session.finish()
        session.showLog()
        #expect(session.screen == .log)
        #expect(session.justFinished != nil)
        #expect(session.logArrivals == 1)
    }
}
