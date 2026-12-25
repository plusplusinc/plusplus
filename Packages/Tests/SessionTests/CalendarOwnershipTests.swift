import Calendars
import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

@Suite("The person's own calendars and events, and another install's, left alone")
struct CalendarOwnershipTests {
    private let defaults: UserDefaults
    private let plan = Self.plan(["Push", "Pull"])

    init() throws {
        defaults = try #require(UserDefaults(suiteName: "CalendarOwnershipTests.\(UUID())"))
    }

    /// Workouts on the days from tomorrow.
    private static func plan(_ names: [String]) -> CalendarPlan {
        CalendarPlan(
            upcoming: names.enumerated().map { index, name in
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

    private func calendar(_ fake: FakeCalendars, plan: CalendarPlan? = nil) -> WorkoutCalendar {
        let calendar = WorkoutCalendar(client: fake.client, defaults: defaults)
        calendar.follow(plan ?? self.plan)
        return calendar
    }

    private func turnedOn(_ fake: FakeCalendars) async -> WorkoutCalendar {
        let calendar = calendar(fake)
        await calendar.choose(true)
        await calendar.landed()
        return calendar
    }

    /// A calendar of the person's, with an event in it the app could take for its own.
    private static func family(title: String = "Family") -> FakeCalendars.Held {
        FakeCalendars.Held(title: title, events: [PlacedEvent(
            id: EventID(local: "theirs", external: "their server's"),
            event: CalendarEvent(title: "Push", startsAt: .now, endsAt: .now),
        )])
    }

    @Test("Nothing but the app's calendar is ever written to or deleted")
    func othersUntouched() async {
        let fake = FakeCalendars(.allowed)
        let theirs = ["family": Self.family(), "namesake": Self.family(title: "PlusPlus")]
        fake.phone.withLock { $0.calendars = theirs }
        let calendar = await turnedOn(fake)
        calendar.follow(Self.plan(["Legs"]))
        await calendar.landed()
        await calendar.choose(false)
        await calendar.landed()
        fake.phone.withLock { phone in
            #expect(phone.touched == ["made 1", "made 1", "made 1"])
            #expect(phone.calendars.mapValues(\.events) == theirs.mapValues(\.events))
        }
    }

    @Test("An event the person added or copied into it stays, through a rewrite and turning it off")
    func ownEventsStay() async throws {
        let fake = FakeCalendars(.allowed)
        let calendar = await turnedOn(fake)
        let theirs = try fake.phone.withLock { phone in
            let first = try #require(phone.calendars["made 1"]?.events.first)
            let copies = [
                PlacedEvent(id: EventID(local: "copy", external: "new"), event: first.event),
                PlacedEvent(
                    id: EventID(local: "import", external: first.id.external), event: first.event,
                ),
            ]
            let theirs = Self.family().events + copies
            phone.calendars["made 1"]?.events += theirs
            return theirs
        }
        calendar.follow(Self.plan(["Legs"]))
        await calendar.landed()
        #expect(fake.titles?.contains("Legs") == true)
        #expect(fake.ours.first?.events.count == theirs.count + 1)
        await calendar.choose(false)
        await calendar.landed()
        #expect(fake.ours.first?.events == theirs)
    }

    @Test(
        "Turning it off keeps an event of the person's own years away",
        arguments: [-40, -3, 3, 40],
    )
    func farEventsStay(years: Int) async throws {
        let fake = FakeCalendars(.allowed)
        let calendar = await turnedOn(fake)
        let far = try #require(Calendar.current.date(byAdding: .year, value: years, to: .now))
        fake.phone.withLock {
            $0.calendars["made 1"]?.events.append(PlacedEvent(
                id: EventID(local: "theirs", external: nil),
                event: CalendarEvent(title: "Marathon", startsAt: far, endsAt: far),
            ))
        }
        await calendar.choose(false)
        await calendar.landed()
        #expect(fake.ours.first?.events.map(\.id.local) == ["theirs"])
    }

    @Test("One of its events the person made repeat stays, through a change and turning it off")
    func repeatStays() async throws {
        let fake = FakeCalendars(.allowed)
        let calendar = await turnedOn(fake)
        let times = try fake.phone.withLock { phone in
            let first = try #require(phone.calendars["made 1"]?.events.first)
            let times = (0 ..< 3).map { day in
                let start = first.event.startsAt.addingTimeInterval(Double(day) * 86400)
                return PlacedEvent(
                    id: first.id,
                    event: CalendarEvent(title: "Push", startsAt: start, endsAt: start),
                    repeats: true,
                )
            }
            phone.calendars["made 1"]?.events.removeFirst()
            phone.calendars["made 1"]?.events.insert(contentsOf: times, at: 0)
            return times
        }
        calendar.follow(Self.plan(["Legs", "Pull"]))
        await calendar.landed()
        #expect(fake.ours.first?.events.filter(\.repeats) == times)
        #expect(fake.ours.first?.events.filter { !$0.repeats }.map(\.event.title).sorted()
            == ["Legs", "Pull"])
        await calendar.choose(false)
        await calendar.landed()
        #expect(fake.ours.first?.events == times)
    }

    @Test("With its id changed by a sync, the calendar is found by its events, and kept up")
    func resynced() async {
        let fake = FakeCalendars(.allowed)
        let calendar = await turnedOn(fake)
        fake.phone.withLock { $0.calendars["namesake"] = Self.family(title: "PlusPlus") }
        fake.resync("made 1", as: "synced")
        calendar.follow(Self.plan(["Legs"]))
        await calendar.landed()
        #expect(calendar.status == .on)
        fake.phone.withLock { phone in
            #expect(phone.made == 1)
            #expect(phone.calendars["synced"]?.events.map(\.event.title) == ["Legs"])
        }
        fake.resync("synced", as: "synced again")
        await calendar.choose(false)
        await calendar.landed()
        fake.phone.withLock { #expect(Array($0.calendars.keys) == ["namesake"]) }
    }

    @Test("With nothing saved, as after a reinstall, it makes its own beside another install's")
    func reinstalled() async throws {
        let fake = FakeCalendars(.allowed)
        _ = await turnedOn(fake)
        let before = fake.phone.withLock { $0.calendars["made 1"]?.events }
        let fresh = try #require(UserDefaults(suiteName: "CalendarOwnershipTests.\(UUID())"))
        let reinstalled = WorkoutCalendar(client: fake.client, defaults: fresh)
        reinstalled.follow(plan)
        await reinstalled.choose(true)
        await reinstalled.landed()
        reinstalled.follow(Self.plan(["Legs"]))
        await reinstalled.landed()
        await reinstalled.choose(false)
        await reinstalled.landed()
        fake.phone.withLock { phone in
            #expect(phone.touched == ["made 1", "made 2", "made 2", "made 2"])
            #expect(phone.calendars.mapValues(\.events) == ["made 1": before])
        }
    }

    @Test("The app's events moved into the person's own calendar don't make it the app's")
    func movedOut() async {
        let fake = FakeCalendars(.allowed)
        let calendar = await turnedOn(fake)
        let theirs = fake.phone.withLock { phone in
            var own = Self.family(title: "PlusPlus")
            own.events += phone.calendars["made 1"]?.events ?? []
            phone.calendars = ["namesake": own]
            return own.events
        }
        calendar.refresh()
        await calendar.landed()
        #expect(calendar.status == .off)
        await calendar.choose(true)
        await calendar.landed()
        await calendar.choose(false)
        await calendar.landed()
        fake.phone.withLock { phone in
            #expect(phone.touched == ["made 1", "made 2", "made 2"])
            #expect(phone.calendars.mapValues(\.events) == ["namesake": theirs])
        }
    }
}
