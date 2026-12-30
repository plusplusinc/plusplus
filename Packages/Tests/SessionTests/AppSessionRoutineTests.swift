import Foundation
import Health
import SwiftData
import Testing
@testable import Session
@testable import WorkoutStore

/// The routine through the session: a change is stored, a deleted workout leaves the order,
/// what is up follows the log, and the workout screen's Add to routine puts a workout last. A
/// relaunch is a second store over the same container.
@Suite("Session routine")
struct AppSessionRoutineTests: StoreFixture {
    let container: ModelContainer
    /// With a row, so it can start.
    let push = Workout(
        name: "Push",
        exercises: Exercise.builtIn(id: "push-up")
            .map { [WorkoutExercise(exercise: $0, weightUnit: .pounds)] } ?? [],
    )
    private let pull = Workout(
        name: "Pull",
        exercises: Exercise.builtIn(id: "push-up")
            .map { [WorkoutExercise(exercise: $0, weightUnit: .pounds)] } ?? [],
    )

    init() async throws {
        container = try .inMemory()
        for workout in [push, pull] {
            try await relaunch().save(workout, at: Date(timeIntervalSinceReferenceDate: 1))
        }
    }

    private func session() -> AppSession {
        AppSession(workout: push, store: relaunch(), namer: .muscleGroupsOnly)
    }

    @Test("Each change to the routine is stored, the last landing last")
    func changesStored() async throws {
        let session = session()
        session.setRoutine(Subroutine(trainingDays: [2]))
        session.setRoutine(Subroutine(trainingDays: [2], order: [push.id]))
        let before = session.routine
        // A late save of the plan before the last, still on its way behind the saves before it:
        // only the saves' order keeps it from landing over the last, which, sent at once,
        // would land first.
        let landed = session.routineSave
        let store = relaunch()
        let late = Task {
            await landed?.value
            try? await store.save(before)
        }
        session.routineSave = late
        var changed = session.routine.first
        changed.trainingDays.insert(4)
        changed.add(pull.id)
        changed.reorder([pull.id, push.id])
        session.setRoutine(changed)
        await late.value
        await session.routineLanded()
        let stored = try await relaunch().routine().first
        #expect(stored.trainingDays == [2, 4])
        #expect(stored.order == [pull.id, push.id])
    }

    @Test("A deleted workout leaves the order on screen and in the store")
    func deleteLeavesOrder() async throws {
        let session = session()
        session.setRoutine(Subroutine(trainingDays: [2], order: [push.id, pull.id]))
        await session.routineLanded()
        await session.delete(pull.id)
        #expect(session.routine.first.order == [push.id])
        #expect(try await relaunch().routine().first.order == [push.id])
    }

    @Test("A delete before the list was ever read takes only that workout out of the order")
    func deleteBeforeListRead() async throws {
        let legs = Workout(name: "Legs")
        try await relaunch().save(legs, at: Date(timeIntervalSinceReferenceDate: 1))
        let session = session()
        session.setRoutine(Subroutine(trainingDays: [2], order: [push.id, pull.id, legs.id]))
        await session.routineLanded()
        await session.delete(pull.id)
        #expect(session.routine.first.order == [push.id, legs.id])
        #expect(try await relaunch().routine().first.order == [push.id, legs.id])
    }

    @Test("The open workout cleared to nothing leaves the order once the list is read")
    func clearedOpenWorkout() async {
        let cleared = Workout()
        let session = AppSession(workout: cleared, store: relaunch(), namer: .muscleGroupsOnly)
        session.setRoutine(Subroutine(trainingDays: [2], order: [cleared.id, push.id]))
        await session.refreshRecent(weightUnit: .pounds)
        #expect(session.routine.first.order == [push.id])
    }

    @Test("A workout opened from Routine pushes onto Routine, and back returns to Routine")
    func openFromRoutine() async {
        let session = session()
        session.showRoutine()
        await session.open(pull.id, weightUnit: .pounds, from: .routine)
        #expect(session.screen == .routineWorkout)
        #expect(session.current.id == pull.id)
        session.popWorkout()
        #expect(session.screen == .routine)
    }

    @Test("A workout made on Routine goes at the end of the order, and leaves it if left empty")
    func newOnRoutineLeftEmpty() async throws {
        let session = session()
        session.setRoutine(Subroutine(trainingDays: [2], order: [push.id]))
        session.showRoutine()
        await session.startNewInRoutine()
        let made = session.current
        #expect(session.screen == .routineWorkout)
        #expect(made.isEmpty)
        #expect(session.routine.first.order == [push.id, made.id])
        // A read of the list while it is open keeps it, empty as it is.
        await session.refreshRecent(weightUnit: .pounds)
        #expect(session.routine.first.order == [push.id, made.id])
        session.popWorkout()
        #expect(session.screen == .routine)
        #expect(session.routine.first.order == [push.id])
        await session.writesLanded()
        await session.routineLanded()
        #expect(try await relaunch().routine().first.order == [push.id])
    }

    @Test("A workout made on Routine and built stays at the end of the order through a relaunch")
    func newOnRoutineBuilt() async throws {
        let session = session()
        session.setRoutine(Subroutine(trainingDays: [2], order: [push.id]))
        session.showRoutine()
        await session.startNewInRoutine()
        // The plan's save, holding the new workout, lands before the workout's first save.
        await session.routineLanded()
        var built = session.current
        let pushUp = try #require(Exercise.builtIn(id: "push-up"))
        built.exercises = [WorkoutExercise(exercise: pushUp, weightUnit: .pounds)]
        session.save(built)
        session.popWorkout()
        #expect(session.routine.first.order == [push.id, built.id])
        await session.writesLanded()
        await session.routineLanded()
        #expect(try await relaunch().routine().first.order == [push.id, built.id])
    }

    /// Launched on a Wednesday onto Push, the latest edited, with no routine yet; a routine
    /// then set with Pull up from Thursday; then `later` (by default the next day), after
    /// `touch`.
    func newDayAfterLaunch(
        later: TimeInterval = 86400,
        touch: (AppSession) -> Void,
    ) async throws -> AppSession {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let wednesday = try #require(calendar.date(from: DateComponents(
            year: 2026, month: 11, day: 25, hour: 9,
        )))
        try await relaunch().save(push, at: Date(timeIntervalSinceReferenceDate: 2))
        let launch = try await relaunch().launch(
            weightUnit: .pounds, now: wednesday, calendar: calendar,
        )
        #expect(launch.workout?.id == push.id)
        let plan = Subroutine(trainingDays: [5], order: [pull.id])
        try await relaunch().save(plan)
        let session = AppSession(
            launch: launch,
            today: wednesday,
            routine: Routine([plan]),
            store: relaunch(),
            namer: .muscleGroupsOnly,
            health: HealthSaving(client: .unavailable),
        )
        touch(session)
        session.now = { wednesday.addingTimeInterval(later) }
        await session.newDay(weightUnit: .pounds, calendar: calendar)
        return session
    }

    @Test("At a new day, the workout launch opened, untouched, gives way to the one now up")
    func newDayRepicks() async throws {
        let session = try await newDayAfterLaunch { _ in }
        #expect(session.current.id == pull.id)
        #expect(session.screen == .workout)
    }

    @Test("Start on the workout a new day opened still brings up the Watch app")
    func newDayStartsOnWatch() async throws {
        let session = try await newDayAfterLaunch { _ in }
        let fake = PhoneLinkTests.FakeMirror()
        let link = try PhoneLink(
            session: session,
            mirror: fake.mirror,
            defaults: #require(UserDefaults(suiteName: "AppSessionRoutineTests.\(UUID())")),
        )
        session.start(on: pull.id)
        #expect(session.workoutSession?.workoutID == pull.id)
        #expect(await eventually { fake.opened.withLock { $0 } == 1 })
        _ = link
    }

    @Test("At a new day, a workout edited since launch stays")
    func newDayKeepsEdited() async throws {
        let session = try await newDayAfterLaunch { session in
            var edited = session.current
            edited.name = "Push day"
            session.save(edited)
        }
        #expect(session.current.id == push.id)
    }

    @Test("At a new day, a workout started since launch stays")
    func newDayKeepsStarted() async throws {
        let session = try await newDayAfterLaunch { session in
            session.start(on: session.current.id)
        }
        #expect(session.current.id == push.id)
    }

    @Test("At a new day, a workout with Add exercise open stays, and so does the sheet")
    func newDayKeepsAddExercise() async throws {
        let session = try await newDayAfterLaunch { $0.openAddExercise() }
        #expect(session.current.id == push.id)
        #expect(session.addExercise != nil)
    }

    @Test("At a new day, a workout with a row's sheet open stays, and so does the sheet")
    func newDayKeepsRowSheet() async throws {
        let session = try await newDayAfterLaunch { session in
            session.openRowSheet(RowSheet(id: session.current.exercises[0].id))
        }
        #expect(session.current.id == push.id)
        #expect(session.rowSheet != nil)
    }

    @Test("At a new day away from the workout screen, the workout up is not marked opened")
    func newDayAwayMarksNothing() async throws {
        let session = try await newDayAfterLaunch { $0.showRoutine() }
        #expect(session.current.id == push.id)
        let recent = try await relaunch().workoutsByRecency(weightUnit: .pounds)
        #expect(recent.first?.id == push.id)
    }

    @Test("The open workout deleted from Routine's Add workout leaves the screen on Routine")
    func deleteOpenOnRoutine() async {
        let session = session()
        session.showRoutine()
        await session.delete(push.id)
        #expect(session.screen == .routine)
        #expect(session.current.id != push.id)
    }

    @Test("What is up waits for the log, and moves on at the finish of the one up")
    func upNextFollowsLog() async {
        let session = session()
        let everyDay = Subroutine(trainingDays: Set(1 ... 7), order: [push.id, pull.id])
        session.setRoutine(everyDay)
        #expect(session.upNext == nil)
        await session.refreshLog()
        #expect(session.upNext?.workoutID == push.id)
        #expect(session.upNext?.isUp == true)
        session.start(on: push.id)
        session.finish()
        #expect(session.upNext?.workoutID == pull.id)
    }

    @Test("Add to routine on the workout screen puts it last, stored, and stays on the workout")
    func addFromWorkoutScreen() async throws {
        let session = session()
        session.setRoutine(Subroutine(trainingDays: [2], order: [pull.id]))
        let screen = session.screen
        session.addToRoutine(push.id)
        #expect(session.routine.first.order == [pull.id, push.id])
        #expect(session.screen == screen)
        await session.routineLanded()
        #expect(try await relaunch().routine().first.order == [pull.id, push.id])
    }

    @Test("Add to routine on a workout already in the order moves nothing")
    func addFromWorkoutScreenInOrder() {
        let session = session()
        session.setRoutine(Subroutine(trainingDays: [2], order: [push.id, pull.id]))
        session.addToRoutine(push.id)
        #expect(session.routine.first.order == [push.id, pull.id])
    }
}
