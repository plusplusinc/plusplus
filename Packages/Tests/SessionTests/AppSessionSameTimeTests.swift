import Calendars
import Foundation
import Reminders
import SwiftData
import Testing
@testable import Session
@testable import WorkoutStore

/// Lifting and running, both every day at 11:59 PM, on a morning.
@Suite("Session with two subroutines at the same time")
struct AppSessionSameTimeTests: StoreFixture {
    let container: ModelContainer
    private let push = Self.workout("Push")
    private let run = Self.workout("Easy run")
    private let stretch = Self.workout("Stretch")
    private let lifting: Subroutine
    private let running: Subroutine
    private let fake = FakeReminders(.allowed)
    private let phone = FakeCalendars(.allowed)
    private let defaults: UserDefaults

    init() async throws {
        container = try .inMemory()
        defaults = try #require(UserDefaults(suiteName: "AppSessionSameTimeTests.\(UUID())"))
        let times = WorkoutTimes(.constant, usual: 1439)
        lifting = Subroutine(trainingDays: Set(1 ... 7), order: [push.id], seed: 1, times: times)
        running = Subroutine(trainingDays: Set(1 ... 7), order: [run.id], seed: 2, times: times)
        for workout in [push, run, stretch] {
            try await relaunch().save(workout, at: Self.at(1))
        }
    }

    /// Tuesday, Nov 24, 2026, at `hour`.
    private static func today(_ hour: Int) -> Date {
        Calendar.current.date(
            from: DateComponents(year: 2026, month: 11, day: 24, hour: hour),
        ) ?? .distantPast
    }

    private func session(on open: Workout) async -> AppSession {
        let reminders = WorkoutReminders(client: fake.client, defaults: defaults) { Self.today(6) }
        await reminders.choose(.tenMinutes)
        let session = AppSession(
            workout: open,
            store: relaunch(),
            namer: .muscleGroupsOnly,
            reminders: reminders,
            calendar: WorkoutCalendar(client: phone.client, defaults: defaults),
            defaults: defaults,
        )
        session.now = { Self.today(6) }
        session.setRoutine(Routine([lifting, running]))
        await session.refreshRecent(weightUnit: .pounds)
        await session.refreshLog()
        await session.landReminders()
        return session
    }

    /// The bodies of today's reminders as they wait, once each change so far has landed.
    private func reminded(_ session: AppSession) async -> [String]? {
        await session.landReminders()
        return fake.waiting?.filter { $0.day == "2026-11-24" }.map(\.body)
    }

    @Test("Each has its reminder, and one started, discarded, or finished leaves the other's")
    func reminders() async {
        let session = await session(on: push)
        #expect(await reminded(session) == ["Push", "Easy run"])
        session.start(on: push.id, at: Self.today(6))
        #expect(await reminded(session) == ["Easy run"])
        session.discard()
        #expect(await reminded(session) == ["Push", "Easy run"])
        session.start(on: push.id, at: Self.today(6))
        session.finish(at: Self.today(7))
        #expect(await reminded(session) == ["Easy run"])
    }

    @Test("Each has its event, and one started, discarded, or finished changes neither's")
    func events() async {
        let session = await session(on: push)
        await session.calendar.choose(true)
        await session.landCalendar()
        let before = phone.ours.first?.events
        #expect(phone.titles?.count == 28)
        #expect(before?.filter { $0.event.startsAt < Self.today(24) }.map(\.event.title)
            == ["Push", "Easy run"])
        for ends in [false, true] {
            session.start(on: push.id, at: Self.today(6))
            await session.landCalendar()
            if ends {
                session.finish(at: Self.today(7))
            } else {
                session.discard()
            }
            await session.landCalendar()
        }
        #expect(phone.phone.withLock { $0.changes.count } == 1)
        #expect(phone.ours.first?.events == before)
        // The next day, the run missed goes, and the lifting done stays.
        session.now = { Self.today(30) }
        await session.landCalendar()
        #expect(phone.ours.first?.events.filter { $0.event.startsAt < Self.today(24) }
            .map(\.event.title) == ["Push"])
        // Lifting removed, what was done of it stays, and none of the runs change.
        session.setRoutine(Routine([running]))
        await session.landCalendar()
        #expect(phone.titles == ["Push"] + Array(repeating: "Easy run", count: 14))
        #expect(phone.phone.withLock { $0.changes.last?.changed.isEmpty } == true)
        #expect(phone.phone.withLock { $0.changes.last?.added.isEmpty } == true)
    }

    @Test("A workout in neither takes both of today's reminders while it is in progress")
    func neither() async {
        let session = await session(on: stretch)
        session.start(on: stretch.id, at: Self.today(6))
        #expect(await reminded(session) == [])
        session.finish(at: Self.today(7))
        #expect(await reminded(session) == ["Push", "Easy run"])
    }

    @Test("A reminder's tap opens its own workout, and one whose subroutine is gone, the next")
    func taps() async {
        let session = await session(on: stretch)
        session.followReminderTaps { false }
        fake.tap(running.id)
        #expect(await eventually { session.current.id == run.id })
        fake.tap(lifting.id)
        #expect(await eventually { session.current.id == push.id })
        fake.tap(running.id)
        #expect(await eventually { session.current.id == run.id })
        fake.tap(UUID())
        #expect(await eventually { session.current.id == push.id })
    }

    @Test("What a tap opened stays at a new day, from either side of the new day's read")
    func tapAtNewDay() async {
        let session = await session(on: stretch)
        await session.openWorkoutUp(in: running.id)
        session.now = { Self.today(30) }
        await session.openWorkoutUp(in: running.id)
        await session.newDay(weightUnit: .pounds)
        #expect(session.current.id == run.id)
        session.now = { Self.today(54) }
        let newDay = Task { await session.newDay(weightUnit: .pounds) }
        await Task.yield()
        await session.openWorkoutUp(in: running.id)
        await newDay.value
        #expect(session.current.id == run.id)
    }
}
