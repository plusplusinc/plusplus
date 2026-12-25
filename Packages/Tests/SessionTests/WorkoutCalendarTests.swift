import Calendars
import Foundation
import Synchronization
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

    @Test("Not found at one look, it reads off, and the next that finds it goes on with it")
    func late() async {
        let fake = FakeCalendars(.allowed)
        let calendar = await turnedOn(fake)
        let synced = fake.phone.withLock { $0.calendars }
        for turnsOn in [false, true] {
            fake.phone.withLock { $0.calendars = [:] }
            calendar.refresh()
            await calendar.landed()
            #expect(calendar.status == .off)
            fake.phone.withLock { $0.calendars = synced }
            if turnsOn {
                await calendar.choose(true)
            } else {
                calendar.refresh()
            }
            await calendar.landed()
            #expect(calendar.status == .on)
        }
        // Turned off while it is away, it goes once it is back.
        fake.phone.withLock { $0.calendars = [:] }
        await calendar.choose(false)
        await calendar.landed()
        fake.phone.withLock { $0.calendars = synced }
        calendar.refresh()
        await calendar.landed()
        #expect(fake.ours.isEmpty)
        #expect(fake.phone.withLock { $0.made } == 1)
    }

    @Test("Closed between saving its events and keeping that, it adds none again")
    func closedMidWrite() async throws {
        let fake = FakeCalendars(.allowed)
        fake.phone.withLock { $0.calendars["made"] = FakeCalendars.Held(title: "PlusPlus") }
        let writer = WorkoutCalendarWriter(client: fake.client)
        let kept = Mutex<[[PlacedEvent]]>([])
        try await writer.write(plan, in: "made", written: [], now: .now) { events in
            kept.withLock { $0.append(events) }
        }
        // What was kept before the events were saved is all a new launch has.
        let before = try #require(kept.withLock { $0.first })
        try await writer.write(plan, in: "made", written: before, now: .now) { _ in }
        #expect(fake.titles == ["Push", "Pull"])
        #expect(fake.phone.withLock { $0.changes.count } == 1)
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

    @Test("An account that refuses the calendar, drops it, or locks it gives way to the next")
    func accounts() async {
        let fake = FakeCalendars(.allowed)
        fake.phone.withLock {
            $0.accounts = [
                CalendarAccount(id: "iCloud", kind: .iCloud, isDefault: false),
                CalendarAccount(id: "work", kind: .other, isDefault: true),
                CalendarAccount(id: "school", kind: .other, isDefault: false),
                CalendarAccount(id: "phone", kind: .local, isDefault: false),
            ]
            $0.refusing = ["iCloud"]
            $0.dropping = ["work"]
            $0.locking = ["school"]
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
