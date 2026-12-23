import Foundation
import Health
import SwiftData
import Testing
@testable import Session
@testable import WorkoutStore

/// The week plan through the session: a change is stored, a deleted workout leaves the order,
/// what is up follows the log, and the workout screen's Add to routine puts a workout last. A
/// relaunch is a second store over the same container.
@Suite("Session week plan")
struct AppSessionWeekTests {
    private let container: ModelContainer
    /// With a row, so it can start.
    private let push = Workout(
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
        container = try WorkoutStoreContainer.make(mode: .inMemory, schema: Store.schema)
        for workout in [push, pull] {
            try await relaunch().save(workout, at: Date(timeIntervalSinceReferenceDate: 1))
        }
    }

    private func relaunch() -> Store {
        Store(modelContainer: container)
    }

    private func session() -> AppSession {
        AppSession(workout: push, store: relaunch(), namer: .muscleGroupsOnly)
    }

    @Test("Each change to the week plan is stored, the last landing last")
    func changesStored() async throws {
        let session = session()
        session.setWeekPlan(WeekPlan(trainingDays: [2]))
        session.setWeekPlan(WeekPlan(trainingDays: [2], order: [push.id]))
        var changed = session.weekPlan
        changed.trainingDays.insert(4)
        changed.add(pull.id)
        changed.reorder([pull.id, push.id])
        session.setWeekPlan(changed)
        await session.weekPlanLanded()
        let stored = try await relaunch().weekPlan()
        #expect(stored.trainingDays == [2, 4])
        #expect(stored.order == [pull.id, push.id])
    }

    @Test("A deleted workout leaves the order on screen and in the store")
    func deleteLeavesOrder() async throws {
        let session = session()
        session.setWeekPlan(WeekPlan(trainingDays: [2], order: [push.id, pull.id]))
        await session.weekPlanLanded()
        await session.delete(pull.id)
        #expect(session.weekPlan.order == [push.id])
        #expect(try await relaunch().weekPlan().order == [push.id])
    }

    @Test("A delete before the list was ever read takes only that workout out of the order")
    func deleteBeforeListRead() async throws {
        let legs = Workout(name: "Legs")
        try await relaunch().save(legs, at: Date(timeIntervalSinceReferenceDate: 1))
        let session = session()
        session.setWeekPlan(WeekPlan(trainingDays: [2], order: [push.id, pull.id, legs.id]))
        await session.weekPlanLanded()
        await session.delete(pull.id)
        #expect(session.weekPlan.order == [push.id, legs.id])
        #expect(try await relaunch().weekPlan().order == [push.id, legs.id])
    }

    @Test("The open workout cleared to nothing leaves the order once the list is read")
    func clearedOpenWorkout() async {
        let cleared = Workout()
        let session = AppSession(workout: cleared, store: relaunch(), namer: .muscleGroupsOnly)
        session.setWeekPlan(WeekPlan(trainingDays: [2], order: [cleared.id, push.id]))
        await session.refreshRecent(weightUnit: .pounds)
        #expect(session.weekPlan.order == [push.id])
    }

    @Test("A workout opened from Week pushes onto Week, and back returns to Week")
    func openFromWeek() async {
        let session = session()
        session.showWeek()
        await session.open(pull.id, weightUnit: .pounds, from: .week)
        #expect(session.screen == .weekWorkout)
        #expect(session.current.id == pull.id)
        session.popWorkout()
        #expect(session.screen == .week)
    }

    @Test("A workout made on Week goes at the end of the order, and leaves it if left empty")
    func newOnWeekLeftEmpty() async throws {
        let session = session()
        session.setWeekPlan(WeekPlan(trainingDays: [2], order: [push.id]))
        session.showWeek()
        await session.startNewInWeek()
        let made = session.current
        #expect(session.screen == .weekWorkout)
        #expect(made.isEmpty)
        #expect(session.weekPlan.order == [push.id, made.id])
        // A read of the list while it is open keeps it, empty as it is.
        await session.refreshRecent(weightUnit: .pounds)
        #expect(session.weekPlan.order == [push.id, made.id])
        session.popWorkout()
        #expect(session.screen == .week)
        #expect(session.weekPlan.order == [push.id])
        await session.writesLanded()
        await session.weekPlanLanded()
        #expect(try await relaunch().weekPlan().order == [push.id])
    }

    @Test("A workout made on Week and built stays at the end of the order through a relaunch")
    func newOnWeekBuilt() async throws {
        let session = session()
        session.setWeekPlan(WeekPlan(trainingDays: [2], order: [push.id]))
        session.showWeek()
        await session.startNewInWeek()
        // The plan's save, holding the new workout, lands before the workout's first save.
        await session.weekPlanLanded()
        var built = session.current
        let pushUp = try #require(Exercise.builtIn(id: "push-up"))
        built.exercises = [WorkoutExercise(exercise: pushUp, weightUnit: .pounds)]
        session.save(built)
        session.popWorkout()
        #expect(session.weekPlan.order == [push.id, built.id])
        await session.writesLanded()
        await session.weekPlanLanded()
        #expect(try await relaunch().weekPlan().order == [push.id, built.id])
    }

    /// Launched on a Wednesday onto Push, the latest edited, with no routine yet; a routine
    /// then set with Pull up from Thursday; then the next day, after `touch`.
    private func newDayAfterLaunch(touch: (AppSession) -> Void) async throws -> AppSession {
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
        let plan = WeekPlan(trainingDays: [5], order: [pull.id])
        try await relaunch().save(plan)
        let session = AppSession(
            launch: launch,
            today: wednesday,
            weekPlan: plan,
            store: relaunch(),
            namer: .muscleGroupsOnly,
            health: HealthSaving(client: .unavailable),
        )
        touch(session)
        session.now = { wednesday.addingTimeInterval(86400) }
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
            defaults: #require(UserDefaults(suiteName: "AppSessionWeekTests.\(UUID())")),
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

    @Test("At a new day away from the workout screen, the workout up is not marked opened")
    func newDayAwayMarksNothing() async throws {
        let session = try await newDayAfterLaunch { $0.showWeek() }
        #expect(session.current.id == push.id)
        let recent = try await relaunch().workoutsByRecency(weightUnit: .pounds)
        #expect(recent.first?.id == push.id)
    }

    @Test("The open workout deleted from Week's Add workout leaves the screen on Week")
    func deleteOpenOnWeek() async {
        let session = session()
        session.showWeek()
        await session.delete(push.id)
        #expect(session.screen == .week)
        #expect(session.current.id != push.id)
    }

    @Test("What is up waits for the log, and moves on at the finish of the one up")
    func upNextFollowsLog() async {
        let session = session()
        let everyDay = WeekPlan(trainingDays: Set(1 ... 7), order: [push.id, pull.id])
        session.setWeekPlan(everyDay)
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
        session.setWeekPlan(WeekPlan(trainingDays: [2], order: [pull.id]))
        let screen = session.screen
        session.addToWeek(push.id)
        #expect(session.weekPlan.order == [pull.id, push.id])
        #expect(session.screen == screen)
        await session.weekPlanLanded()
        #expect(try await relaunch().weekPlan().order == [pull.id, push.id])
    }

    @Test("Edits after a launch whose week plan didn't load are made to the stored one")
    func unreadPlanKeepsStored() async throws {
        let legs = Workout(name: "Legs")
        try await relaunch().save(legs, at: Date(timeIntervalSinceReferenceDate: 1))
        try await relaunch().save(WeekPlan(trainingDays: [2, 4], order: [push.id, pull.id]))
        let session = AppSession(
            launch: .workout(push),
            weekPlan: nil,
            store: relaunch(),
            namer: .muscleGroupsOnly,
            health: HealthSaving(client: .unavailable),
        )
        // Tapped on the empty plan showing: each chooses, and is made so to the stored one.
        session.toggleTrainingDay(2)
        session.toggleTrainingDay(3)
        session.addToWeek(legs.id)
        #expect(session.weekPlan.trainingDays == [2, 3])
        await session.weekPlanLanded()
        #expect(session.weekPlan.trainingDays == [2, 3, 4])
        #expect(session.weekPlan.order == [push.id, pull.id, legs.id])
        let read = try await relaunch().weekPlan()
        #expect(read.trainingDays == [2, 3, 4])
        #expect(read.order == [push.id, pull.id, legs.id])
        // Read once, the plan saves as any does.
        session.toggleTrainingDay(4)
        await session.weekPlanLanded()
        #expect(try await relaunch().weekPlan().trainingDays == [2, 3])
    }

    @Test("Add to routine on a workout already in the order moves nothing")
    func addFromWorkoutScreenInOrder() {
        let session = session()
        session.setWeekPlan(WeekPlan(trainingDays: [2], order: [push.id, pull.id]))
        session.addToWeek(push.id)
        #expect(session.weekPlan.order == [push.id, pull.id])
    }
}
