import Calendars
import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

@Suite("The calendar turned on, allowed, and written")
struct WorkoutCalendarTests {
    private let defaults: UserDefaults
    private let plan = Self.plan(["Push", "Pull"])

    init() throws {
        defaults = try #require(UserDefaults(suiteName: "WorkoutCalendarTests.\(UUID())"))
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
            id: "theirs",
            event: CalendarEvent(title: "Push", startsAt: .now, endsAt: .now),
            isOurs: false,
        )])
    }

    @Test("Off until turned on; that asks once and writes; off deletes the calendar")
    func onAndOff() async {
        let fake = FakeCalendars(.notAsked)
        let calendar = calendar(fake)
        calendar.refresh()
        await calendar.landed()
        #expect(calendar.status == .off)
        #expect(fake.asks.withLock { $0 } == 0)
        #expect(fake.ours.isEmpty)
        await calendar.choose(true)
        await calendar.landed()
        #expect(calendar.status == .on)
        #expect(fake.titles == ["Push", "Pull"])
        await calendar.choose(false)
        await calendar.landed()
        #expect(calendar.status == .off)
        #expect(fake.ours.isEmpty)
        await calendar.choose(true)
        await calendar.landed()
        #expect(fake.asks.withLock { $0 } == 1)
        #expect(fake.titles == ["Push", "Pull"])
    }

    @Test("Nothing but the app's calendar is ever written to or deleted")
    func othersUntouched() async {
        let fake = FakeCalendars(.allowed)
        fake.phone.withLock {
            $0.calendars = ["family": Self.family(), "namesake": Self.family(title: "PlusPlus")]
        }
        let calendar = await turnedOn(fake)
        calendar.follow(Self.plan(["Legs"]))
        await calendar.landed()
        await calendar.choose(false)
        await calendar.landed()
        fake.phone.withLock { phone in
            #expect(phone.touched == ["made 1", "made 1", "made 1"])
            #expect(phone.calendars.keys.sorted() == ["family", "namesake"])
            #expect(phone.calendars.values.allSatisfy { $0.events.map(\.id) == ["theirs"] })
        }
    }

    @Test("With events of the person's own in it, turning it off takes away only the app's")
    func ownEventsStay() async {
        let fake = FakeCalendars(.allowed)
        let calendar = await turnedOn(fake)
        fake.phone.withLock { $0.calendars["made 1"]?.events += Self.family().events }
        await calendar.choose(false)
        await calendar.landed()
        #expect(fake.ours.first?.events.map(\.id) == ["theirs"])
    }

    @Test("Turning it off keeps an event of the person's own years away", arguments: [-9, -3, 3, 9])
    func farEventsStay(years: Int) async throws {
        let fake = FakeCalendars(.allowed)
        let calendar = await turnedOn(fake)
        let far = try #require(Calendar.current.date(byAdding: .year, value: years, to: .now))
        fake.phone.withLock {
            $0.calendars["made 1"]?.events.append(PlacedEvent(
                id: "theirs",
                event: CalendarEvent(title: "Marathon", startsAt: far, endsAt: far),
                isOurs: false,
            ))
        }
        await calendar.choose(false)
        await calendar.landed()
        #expect(fake.ours.first?.events.map(\.id) == ["theirs"])
    }

    @Test("Made, but with its first events refused, it is written again and not made twice")
    func firstWriteFails() async {
        let fake = FakeCalendars(.allowed)
        fake.phone.withLock { $0.failsNext = true }
        let calendar = await turnedOn(fake)
        #expect(fake.titles == [])
        calendar.refresh()
        await calendar.landed()
        #expect(fake.phone.withLock { $0.made } == 1)
        #expect(fake.titles == ["Push", "Pull"])
    }

    @Test("Deleted in Calendar, it reads off and isn't made again until turned on")
    func deleted() async {
        let fake = FakeCalendars(.allowed)
        let calendar = await turnedOn(fake)
        fake.phone.withLock { $0.calendars = [:] }
        calendar.refresh()
        await calendar.landed()
        #expect(calendar.status == .off)
        calendar.follow(Self.plan(["Legs"]))
        await calendar.landed()
        #expect(fake.phone.withLock { $0.made } == 1)
        await calendar.choose(true)
        await calendar.landed()
        #expect(calendar.status == .on)
        #expect(fake.titles == ["Legs"])
    }

    @Test("Refused, it says so and writes nothing, until allowed in iOS Settings")
    func refused() async {
        let fake = FakeCalendars(.notAsked)
        fake.answer.withLock { $0 = .refused }
        let calendar = await turnedOn(fake)
        #expect(calendar.status == .refused)
        #expect(fake.ours.isEmpty)
        fake.access.withLock { $0 = .allowed }
        calendar.refresh()
        await calendar.landed()
        #expect(calendar.status == .on)
        #expect(fake.titles == ["Push", "Pull"])
        fake.access.withLock { $0 = .refused }
        calendar.refresh()
        calendar.follow(Self.plan(["Legs"]))
        await calendar.landed()
        #expect(calendar.status == .refused)
        #expect(fake.titles == ["Push", "Pull"])
        // Turned off meanwhile, it goes once it can.
        await calendar.choose(false)
        await calendar.landed()
        #expect(calendar.status == .off)
        fake.access.withLock { $0 = .allowed }
        calendar.refresh()
        await calendar.landed()
        #expect(fake.ours.isEmpty)
    }

    @Test("A relaunch keeps it on, and writes nothing before the workouts are known")
    func relaunch() async {
        let fake = FakeCalendars(.allowed)
        _ = await turnedOn(fake)
        let relaunched = WorkoutCalendar(client: fake.client, defaults: defaults)
        relaunched.refresh()
        await relaunched.landed()
        #expect(relaunched.status == .on)
        #expect(fake.phone.withLock { $0.touched.count } == 1)
        relaunched.follow(Self.plan([]))
        await relaunched.landed()
        #expect(fake.titles == [])
    }

    @Test("After a reinstall, or with its id lost, the calendar the app made is taken up again")
    func found() async throws {
        let fake = FakeCalendars(.allowed)
        _ = await turnedOn(fake)
        let fresh = try #require(UserDefaults(suiteName: "WorkoutCalendarTests.\(UUID())"))
        let reinstalled = WorkoutCalendar(client: fake.client, defaults: fresh)
        reinstalled.follow(plan)
        await reinstalled.choose(true)
        await reinstalled.landed()
        #expect(fake.phone.withLock { $0.made } == 1)
        fake.phone
            .withLock { $0.calendars = ["synced": $0.calendars["made 1"]].compactMapValues(\.self) }
        reinstalled.refresh()
        await reinstalled.landed()
        #expect(reinstalled.status == .on)
        await reinstalled.choose(false)
        await reinstalled.landed()
        #expect(fake.ours.isEmpty)
    }

    @Test("An account that refuses the calendar, or drops it, gives way to the next")
    func accounts() async {
        let fake = FakeCalendars(.allowed)
        fake.phone.withLock {
            $0.accounts = [
                CalendarAccount(id: "iCloud", kind: .iCloud, isDefault: false),
                CalendarAccount(id: "work", kind: .other, isDefault: true),
                CalendarAccount(id: "phone", kind: .local, isDefault: false),
            ]
            $0.refusing = ["iCloud"]
            $0.dropping = ["work"]
        }
        _ = await turnedOn(fake)
        #expect(fake.ours.map(\.account) == ["phone"])
        // None left to take one: it reads off.
        await #expect(turnedOnWithNoAccount() == .off)
    }

    private func turnedOnWithNoAccount() async -> CalendarStatus {
        let fake = FakeCalendars(.allowed)
        fake.phone.withLock { $0.accounts = [] }
        defaults.removeObject(forKey: WorkoutCalendar.idKey)
        return await turnedOn(fake).status
    }

    @Test("With no workout coming none is made, though it is on")
    func nothingComing() async {
        let fake = FakeCalendars(.allowed)
        let calendar = calendar(fake, plan: Self.plan([]))
        await calendar.choose(true)
        await calendar.landed()
        #expect(calendar.status == .on)
        #expect(fake.ours.isEmpty)
        calendar.follow(plan)
        await calendar.landed()
        #expect(fake.titles == ["Push", "Pull"])
    }

    @Test("A write or a delete that fails is made at the next look")
    func failures() async {
        let fake = FakeCalendars(.allowed)
        let calendar = await turnedOn(fake)
        fake.phone.withLock { $0.failsNext = true }
        calendar.follow(Self.plan(["Legs"]))
        await calendar.landed()
        #expect(fake.titles == ["Push", "Pull"])
        calendar.refresh()
        await calendar.landed()
        #expect(fake.titles == ["Legs"])
        fake.phone.withLock { $0.failsNext = true }
        await calendar.choose(false)
        await calendar.landed()
        #expect(fake.titles == ["Legs"])
        calendar.refresh()
        await calendar.landed()
        #expect(fake.ours.isEmpty)
    }
}
