import Foundation
import Reminders
import SwiftData
import Testing
@testable import Session
@testable import WorkoutStore

/// The workouts coming, as the session keeps them and its reminders follow, and a reminder's tap.
@Suite("Session upcoming workouts")
struct AppSessionUpcomingTests {
    private let container: ModelContainer
    private let push = Self.workout("Push")
    private let pull = Self.workout("Pull")
    private let fake = FakeReminders(.allowed)
    private let defaults: UserDefaults

    init() async throws {
        container = try WorkoutStoreContainer.make(mode: .inMemory, schema: Store.schema)
        defaults = try #require(UserDefaults(suiteName: "AppSessionUpcomingTests.\(UUID())"))
        for workout in [push, pull] {
            try await Store(modelContainer: container)
                .save(workout, at: Date(timeIntervalSinceReferenceDate: 1))
        }
    }

    private static func workout(_ name: String) -> Workout {
        Workout(
            name: name,
            exercises: Exercise.builtIn(id: "push-up")
                .map { [WorkoutExercise(exercise: $0, weightUnit: .pounds)] } ?? [],
        )
    }

    /// Every day, or `days`, at one minute to midnight, Push then Pull, a reminder ten minutes
    /// before. `clock` is what the reminders go by.
    private func session(
        on open: Workout? = nil,
        clock: @escaping () -> Date = { .now },
        calendar: WorkoutCalendar = WorkoutCalendar(client: .unavailable),
        days: Set<Int> = Set(1 ... 7),
    ) async -> AppSession {
        let reminders = WorkoutReminders(client: fake.client, defaults: defaults, now: clock)
        await reminders.choose(.tenMinutes)
        let session = AppSession(
            workout: open ?? push,
            store: Store(modelContainer: container),
            namer: .muscleGroupsOnly,
            reminders: reminders,
            calendar: calendar,
            defaults: defaults,
        )
        session.setWeekPlan(WeekPlan(
            trainingDays: days,
            order: [push.id, pull.id],
            times: WorkoutTimes(.constant, usual: 1439),
        ))
        return session
    }

    private func read(_ session: AppSession) async {
        await session.refreshRecent(weightUnit: .pounds)
        await session.refreshLog()
        await session.landReminders()
    }

    @Test("Until the finishes and the names are read, what was scheduled stays")
    func waitsForReads() async {
        let session = await session()
        await session.landReminders()
        #expect(session.upcoming == nil)
        await session.refreshLog()
        await session.landReminders()
        #expect(session.upcoming == nil)
        #expect(fake.waiting == nil)
        await session.refreshRecent(weightUnit: .pounds)
        #expect(await eventually { session.upcoming?.count == 14 })
        await session.landReminders()
        #expect(fake.waiting?.isEmpty == false)
    }

    @Test(
        "The calendar waits for the reads too, with no training days as well, and keeps a day done",
    )
    func calendarFollows() async {
        let phone = FakeCalendars(.allowed)
        let calendar = WorkoutCalendar(client: phone.client, defaults: defaults)
        let session = await session(calendar: calendar)
        await read(session)
        await calendar.choose(true)
        await session.landCalendar()
        #expect(phone.titles?.count == 14)
        #expect(phone.titles?.prefix(2) == ["Push", "Pull"])
        session.start(on: push.id)
        session.finish()
        await session.writesLanded()
        await session.landCalendar()
        // Today's Push stays, and the days after it were right already.
        #expect(phone.titles?.prefix(2) == ["Push", "Pull"])

        let relaunched = await self.session(
            calendar: WorkoutCalendar(client: phone.client, defaults: defaults),
            days: [],
        )
        relaunched.calendar.refresh()
        await relaunched.landCalendar()
        #expect(phone.titles?.count == 14)
        await read(relaunched)
        await relaunched.landCalendar()
        #expect(phone.titles == ["Push"])
    }

    @Test("Every training day of the two weeks from today has its event, and no other day")
    func calendarHoldsEveryTrainingDay() async throws {
        let phone = FakeCalendars(.allowed)
        let trained: Set = [2, 3, 5, 6, 7]
        let session = await session(
            calendar: WorkoutCalendar(client: phone.client, defaults: defaults),
            days: trained,
        )
        // Midweek, noon on Wed, Nov 25, 2026, so today isn't a training day.
        let calendar = Calendar.current
        let noon = try #require(calendar.date(
            from: DateComponents(year: 2026, month: 11, day: 25, hour: 12),
        ))
        session.now = { noon }
        await read(session)
        await session.calendar.choose(true)
        await session.landCalendar()
        let today = calendar.startOfDay(for: noon)
        let days = (0 ..< 14)
            .compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
            .filter { trained.contains(calendar.component(.weekday, from: $0)) }
        let events = try #require(phone.ours.first?.events.map(\.event.startsAt).sorted())
        #expect(days.count == 10)
        #expect(events == days.compactMap {
            calendar.date(bySettingHour: 23, minute: 59, second: 0, of: $0)
        })
    }

    @Test("A change to the plan, a name, the finishes, or the day reaches it with no call")
    func followsEveryChange() async throws {
        let session = await session()
        await read(session)
        #expect(session.upcoming?.first?.name == "Push")
        let calendar = Calendar.current

        session.setTimes(WorkoutTimes(.constant, usual: 1080))
        #expect(await eventually {
            session.upcoming?.first.map { calendar.component(.hour, from: $0.startsAt) } == 18
        })
        var renamed = session.current
        renamed.name = "Push day"
        session.save(renamed)
        #expect(await eventually { session.upcoming?.first?.name == "Push day" })
        let today = try #require(session.upcoming?.first?.startsAt)
        session.start(on: push.id)
        session.finish()
        #expect(await eventually { session.upcoming?.first?.workoutID == pull.id })
        let tomorrow = try #require(session.upcoming?.first?.startsAt)
        #expect(tomorrow > today)
        // Pull, missed, slides to the day after it.
        session.now = { tomorrow.addingTimeInterval(86400) }
        #expect(await eventually {
            session.upcoming?.first.map { $0.startsAt > tomorrow } == true
        })
        #expect(session.upcoming?.first?.workoutID == pull.id)
        // No training day, none coming.
        for day in 1 ... 7 {
            session.toggleTrainingDay(day)
        }
        #expect(await eventually { session.upcoming == [] })
    }

    @Test("A change that leaves the workouts coming as they were sends no reminders")
    func onlyWhereItDiffers() async {
        let session = await session()
        await read(session)
        let sent = fake.sets.withLock { $0.count }
        var edited = session.current
        edited.exercises += Self.workout("").exercises
        session.save(edited)
        await session.newDay(weightUnit: .pounds)
        await session.landReminders()
        #expect(fake.sets.withLock { $0.count } == sent)
    }

    @Test("Today's reminder is off from Start, and back once the workout is discarded")
    func noneMidWorkout() async throws {
        // Early in the day, so today's reminder is always still ahead.
        let morning = Calendar.current.startOfDay(for: .now)
        let session = await session(clock: { morning })
        await read(session)
        let all = try #require(fake.waiting)
        #expect(all.first?.body == "Push")
        session.start(on: push.id)
        #expect(await eventually { fake.waiting == Array(all.dropFirst()) })
        #expect(session.upcoming?.first?.name == "Push")
        session.discard()
        #expect(await eventually { fake.waiting == all })
    }

    @Test("The times set reach the store")
    func timesStored() async throws {
        let session = await session()
        let times = WorkoutTimes(.variable, usual: 1080, byDay: [7: 540])
        session.setTimes(times)
        await session.weekPlanLanded()
        let stored = try await Store(modelContainer: container).weekPlan()
        #expect(stored.times == times)
    }

    @Test("A reminder's tap opens the workout up on the workout screen, from anywhere")
    func tapOpens() async {
        let session = await session(on: pull)
        await read(session)
        session.showLog()
        session.openDrawer()
        // Heard though it came before anything followed it, as one that launches the app does.
        fake.tap()
        session.followReminderTaps { false }
        #expect(await eventually { session.current.id == push.id && !session.isDrawerOpen })
        #expect(session.screen == .workout)
    }

    @Test("A tap while something covers the app opens nothing, and the next one after it does")
    func tapUnderCover() async {
        let session = await session(on: pull)
        await read(session)
        var covers = [true]
        session.followReminderTaps { covers.popLast() ?? false }
        fake.tap()
        #expect(await eventually { covers.isEmpty })
        #expect(session.current.id == pull.id)
        fake.tap()
        #expect(await eventually { session.current.id == push.id })
    }

    @Test("A tap on a finished workout's page, just finished or in Log, opens the one up next")
    func tapFromFinished() async throws {
        let session = await session()
        await read(session)
        session.start(on: push.id)
        let done = try #require(session.workoutSession?.id)
        session.finish()
        session.showFinished()
        #expect(session.screen == .finished)
        await session.openWorkoutUp()
        #expect(session.current.id == pull.id)
        #expect(session.screen == .workout)
        #expect(!session.isDrawerLocked)

        session.openWorkoutSession(done)
        #expect(session.screen == .workoutSession(done))
        await session.openWorkoutUp()
        #expect(session.current.id == pull.id)
        #expect(session.screen == .workout)
    }

    @Test("A tap leaves the workout up as it shows, pushed or not")
    func tapLeavesOneShowing() async {
        let session = await session()
        await read(session)
        await session.open(push.id, weightUnit: .pounds)
        await session.openWorkoutUp()
        #expect(session.screen == .pushedWorkout)
    }

    @Test("A tap leaves a workout in progress, and an open sheet, as they are")
    func tapLeavesWork() async {
        let session = await session(on: pull)
        await read(session)
        session.openRowSheet(RowSheet(id: pull.exercises[0].id))
        await session.openWorkoutUp()
        #expect(session.current.id == pull.id)
        #expect(session.rowSheet != nil)
        session.closeRowSheet()
        session.start(on: pull.id)
        await session.openWorkoutUp()
        #expect(session.current.id == pull.id)
        #expect(session.isInProgress)
        session.discard()
        await session.openWorkoutUp()
        #expect(session.current.id == push.id)
    }
}
