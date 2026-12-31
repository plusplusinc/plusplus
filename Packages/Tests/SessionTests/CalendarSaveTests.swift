import Calendars
import Foundation
import Synchronization
import Testing
@testable import Session
@testable import WorkoutStore

@Suite("Whether the workouts coming are really in the calendar, as the screen says it")
struct CalendarSaveTests {
    private let defaults: UserDefaults
    private let fake = FakeCalendars(.allowed)
    private let calendar: WorkoutCalendar
    private let plan = Self.plan("Push")

    init() throws {
        defaults = try #require(UserDefaults(suiteName: "CalendarSaveTests.\(UUID())"))
        calendar = WorkoutCalendar(client: fake.client, defaults: defaults)
        calendar.follow(plan)
    }

    /// A workout a day from tomorrow, each with the name.
    private static func plan(_ name: String, count: Int = 2) -> CalendarPlan {
        CalendarPlan(
            upcoming: (0 ..< count).map { index in
                UpcomingWorkout(
                    startsAt: .now.addingTimeInterval(Double(index + 1) * 86400),
                    workoutID: UUID(),
                    isNext: index == 0,
                    name: name,
                    minutes: 45,
                )
            },
            trainedAt: [],
        )
    }

    private func turnOn() async {
        await calendar.choose(true)
        await calendar.landed()
    }

    private func look() async {
        calendar.refresh()
        await calendar.landed()
    }

    @Test("Saved, it has the calendar's name and color as they are now, kept once off")
    func saved() async throws {
        await calendar.choose(true)
        // On, with its first write still to land.
        #expect(calendar.status == .on)
        #expect(calendar.save == nil)
        await calendar.landed()
        let next = try #require(plan.upcoming.first?.startsAt)
        #expect(calendar.save == .saved(name: "PlusPlus", color: .made, next: next))
        let blue = CalendarColor(red: 0, green: 0, blue: 1)
        fake.phone.withLock { phone in
            for id in phone.calendars.keys {
                phone.calendars[id]?.title = "Gym"
                phone.calendars[id]?.color = blue
            }
        }
        await look()
        #expect(calendar.save == .saved(name: "Gym", color: blue, next: next))
        await calendar.choose(false)
        await calendar.landed()
        #expect(calendar.save == nil)
        // What its row still shows, dimmed.
        #expect(calendar.name == "Gym")
        #expect(calendar.color == blue)
        #expect(calendar.next != nil)
    }

    @Test("With no workout coming it says nothing, though it is on")
    func nothingComing() async {
        await turnOn()
        calendar.follow(Self.plan("Push", count: 0))
        await calendar.landed()
        #expect(calendar.status == .on)
        #expect(calendar.save == nil)
        #expect(calendar.next == nil)
    }

    /// What Settings draws, dimmed until it is saved.
    @Test("Before it was ever on, it has the next workout as its event would be, and its look")
    func neverOn() throws {
        let next = try #require(calendar.next)
        #expect(next == CalendarEvent(plan.upcoming[0]))
        #expect(next.title == "Push")
        #expect(calendar.name == "PlusPlus")
        #expect(calendar.color == .made)
    }

    @Test("A write that fails, or that leaves a workout out, says so until one works")
    func fails() async throws {
        fake.phone.withLock { $0.failsNext = true }
        await turnOn()
        #expect(calendar.save == .failed)
        fake.phone.withLock { $0.losesAdded = true }
        await look()
        #expect(calendar.save == .failed)
        fake.phone.withLock { $0.losesAdded = false }
        await look()
        let next = try #require(plan.upcoming.first?.startsAt)
        #expect(calendar.save == .saved(name: "PlusPlus", color: .made, next: next))
    }

    @Test("Of two at the same time, one in the calendar doesn't pass for both")
    func oneOfTwo() async throws {
        let first = try #require(plan.upcoming.first)
        calendar.follow(CalendarPlan(
            upcoming: [first, UpcomingWorkout(
                startsAt: first.startsAt,
                subroutineID: UUID(),
                workoutID: UUID(),
                isNext: true,
                name: "Easy run",
                minutes: 30,
            )],
            trained: [],
            first: first.subroutineID,
        ))
        await turnOn()
        #expect(fake.titles?.sorted() == ["Easy run", "Push"])
        #expect(calendar.save == .saved(name: "PlusPlus", color: .made, next: first.startsAt))
        fake.phone.withLock { phone in
            phone.losesAdded = true
            for id in phone.calendars.keys {
                phone.calendars[id]?.events.removeAll { $0.event.title == "Easy run" }
            }
        }
        await look()
        #expect(calendar.save == .failed)
    }

    @Test("A write that fails with another to follow at once is never shown as failed")
    func retriedAtOnce() async {
        await turnOn()
        let saved = calendar.save
        let seen = Mutex<[CalendarSave?]>([])
        fake.phone.withLock { $0.failsNext = true }
        fake.whenChanging.withLock { changing in
            changing = { @MainActor [calendar] in
                // The first of the two writes: something changes under it.
                if seen.withLock({ $0.isEmpty }) {
                    calendar.refresh()
                }
                seen.withLock { $0.append(calendar.save) }
            }
        }
        calendar.follow(Self.plan("Legs"))
        await calendar.landed()
        #expect(seen.withLock { $0 } == [saved, saved])
        #expect(fake.titles == ["Legs", "Legs"])
        #expect(calendar.save != .failed)
    }
}
