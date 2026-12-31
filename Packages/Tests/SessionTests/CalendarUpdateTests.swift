import Calendars
import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

/// Push, Pull, and Legs every day at 6:00 PM, on Tuesday, Nov 24, 2026, over the calendar and the
/// record a build kept before an event had a subroutine.
@Suite("The calendar a build from before subroutines wrote")
struct CalendarUpdateTests {
    private static let push = UUID()
    private static let names = [push: "Push", UUID(): "Pull", UUID(): "Legs"]
    private static let evenings = Subroutine(
        trainingDays: Set(1 ... 7),
        order: [push] + names.keys.filter { $0 != push },
        seed: 1,
        times: WorkoutTimes(.constant, usual: 1080),
    )

    private let defaults: UserDefaults
    private let fake = FakeCalendars(.allowed)

    init() throws {
        defaults = try #require(UserDefaults(suiteName: "CalendarUpdateTests.\(UUID())"))
    }

    private static func nov(_ day: Int, _ hour: Int) -> Date {
        Calendar.current.date(
            from: DateComponents(year: 2026, month: 11, day: day, hour: hour),
        ) ?? .distantPast
    }

    /// What was done by Tuesday night.
    enum Done: CaseIterable {
        case nothing
        /// Monday's, before a finish had a subroutine, and since.
        case yesterday
        case yesterdayCounted
        case today
        case todayCounted
        /// A workout in no subroutine, with today's still to do.
        case another

        var finishes: [WorkoutFinish] {
            switch self {
            case .nothing: []
            case .yesterday: [finish(push, 23)]
            case .yesterdayCounted: [finish(push, 23, evenings.id)]
            case .today: [finish(push, 24)]
            case .todayCounted: [finish(push, 24, evenings.id)]
            case .another: [finish(UUID(), 24)]
            }
        }

        private func finish(
            _ workout: UUID,
            _ day: Int,
            _ subroutine: UUID? = nil,
        ) -> WorkoutFinish {
            WorkoutFinish(
                workoutID: workout,
                startedAt: nov(day, 18),
                endedAt: nov(day, 19),
                subroutineID: subroutine,
            )
        }
    }

    private static func plan(_ routine: Routine, _ done: Done) -> CalendarPlan {
        CalendarPlan(
            upcoming: routine.upcoming(
                finishes: done.finishes,
                now: nov(24, 20),
                calendar: .current,
                minutes: { _ in 45 },
                name: { names[$0] ?? "Run" },
            ),
            trained: Set(done.finishes.map {
                CalendarPlan.Trained(startedAt: $0.startedAt, subroutineID: $0.subroutineID)
            }),
            first: routine.first.id,
        )
    }

    /// The events that build had written for `done`, in the calendar and in its own record, whose
    /// JSON is spelled out here as it wrote it.
    private func write(_ done: Done) throws -> [PlacedEvent] {
        let finished = done.finishes.filter { $0.workoutID == Self.push }.map(\.startedAt)
        let coming = Self.plan(Routine([Self.evenings]), done).upcoming
        let events = finished.map { ("Push", $0) } + coming.map { ($0.name, $0.startsAt) }
        let placed = events.enumerated().map { index, event in
            PlacedEvent(
                id: EventID(local: "before \(index)", external: "before \(index) on the server"),
                event: CalendarEvent(
                    title: event.0, startsAt: event.1, endsAt: event.1.addingTimeInterval(2700),
                ),
            )
        }
        let record: [[String: Any]] = placed.map {
            [
                "id": ["local": $0.id.local, "external": $0.id.external ?? ""],
                "event": [
                    "title": $0.event.title,
                    "startsAt": $0.event.startsAt.timeIntervalSinceReferenceDate,
                    "endsAt": $0.event.endsAt.timeIntervalSinceReferenceDate,
                ],
                "repeats": false,
            ]
        }
        try defaults.set(
            JSONSerialization.data(withJSONObject: record),
            forKey: WorkoutCalendar.writtenKey,
        )
        defaults.set(true, forKey: WorkoutCalendar.isOnKey)
        defaults.set("before", forKey: WorkoutCalendar.idKey)
        fake.phone.withLock {
            $0.calendars["before"] = FakeCalendars.Held(title: "PlusPlus", events: placed)
        }
        return placed
    }

    private func opened(_ plan: CalendarPlan) async -> WorkoutCalendar {
        let calendar = WorkoutCalendar(client: fake.client, defaults: defaults) {
            Self.nov(24, 20)
        }
        calendar.follow(plan)
        calendar.refresh()
        await calendar.landed()
        return calendar
    }

    @Test("With one subroutine, no event is changed, deleted, or doubled", arguments: Done.allCases)
    func untouched(_ done: Done) async throws {
        let before = try write(done)
        let calendar = await opened(Self.plan(Routine([Self.evenings]), done))
        #expect(fake.phone.withLock { $0.touched } == [])
        #expect(fake.ours.map(\.events) == [before])
        guard case .saved = calendar.save else {
            Issue.record("Read back as \(String(describing: calendar.save))")
            return
        }
    }

    /// The one calendar's events, by when they start.
    private var events: [PlacedEvent] {
        (fake.ours.first?.events ?? []).sorted { $0.event.startsAt < $1.event.startsAt }
    }

    @Test(
        "Off, it takes its own calendar with it, and on again makes one",
        arguments: [true, false],
    )
    func offAndOn(landsBetween: Bool) async throws {
        let before = try write(.nothing)
        let plan = Self.plan(Routine([Self.evenings]), .nothing)
        let calendar = await opened(plan)
        await calendar.choose(false)
        if landsBetween {
            await calendar.landed()
            #expect(fake.ours.isEmpty)
        }
        await calendar.choose(true)
        await calendar.landed()
        #expect(fake.ours.count == 1)
        #expect(events.map(\.event) == before.map(\.event))
    }

    @Test("With a time changed before its first write, each event moves, and none is doubled")
    func timeChanged() async throws {
        let before = try write(.yesterday)
        var later = Self.evenings
        later.times = WorkoutTimes(.constant, usual: 1140)
        _ = await opened(Self.plan(Routine([later]), .yesterday))
        // Monday's, done at the time it had, stays there.
        #expect(events.map(\.id) == before.map(\.id))
        #expect(events.map(\.event.startsAt) == [Self.nov(23, 18)] + (24 ..< 38).map {
            Self.nov($0, 19)
        })
    }

    @Test("With a day missed before its first write, that day's goes, and the rest are renamed")
    func missed() async throws {
        let before = try write(.nothing)
        let next = Self.nov(25, 8)
        let plan = CalendarPlan(
            upcoming: Self.evenings.upcoming(
                finishes: [],
                now: next,
                calendar: .current,
                minutes: { _ in 45 },
                name: { Self.names[$0] ?? "" },
            ),
            trained: [],
            first: Self.evenings.id,
        )
        _ = await opened(plan)
        #expect(events.dropLast().map(\.id) == before.dropFirst().map(\.id))
        #expect(events.map(\.event.title) == plan.upcoming.map(\.name))
        #expect(events.first?.event.title == before.first?.event.title)
    }

    @Test(
        "A subroutine added since, at the same time too, adds its events and touches none there",
        arguments: Done.allCases,
        [420, 1080],
    )
    func secondAdded(_ done: Done, time: Int) async throws {
        let before = try write(done)
        let runs = Subroutine(
            trainingDays: Set(1 ... 7),
            order: [UUID()],
            seed: 2,
            times: WorkoutTimes(.constant, usual: time),
        )
        _ = await opened(Self.plan(Routine([Self.evenings, runs]), done))
        let events = try #require(fake.ours.first?.events)
        #expect(Array(events.prefix(before.count)) == before)
        #expect(events.dropFirst(before.count).map(\.event.title)
            == Array(repeating: "Run", count: 14))
    }
}
