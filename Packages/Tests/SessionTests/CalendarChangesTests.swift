import Foundation
import Testing
import WorkoutStore
@testable import Calendars

/// Push, Pull, and Legs on Monday, Tuesday, Thursday, Friday, and Saturday at 6:00 PM; Monday is
/// Nov 23, 2026.
@Suite("What the calendar should hold, and the changes that bring it there")
struct CalendarChangesTests {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York") ?? .gmt
        return calendar
    }()

    private static let push = UUID()
    private static let pull = UUID()
    private static let legs = UUID()
    private static let names = [push: "Push", pull: "Pull", legs: "Legs"]
    private static let minutes = [push: 45, pull: 50, legs: 5]

    private static func nov(_ day: Int, _ hour: Int = 9, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(
            year: 2026, month: 11, day: day, hour: hour, minute: minute,
        )) ?? .distantPast
    }

    private static func plan(
        days: Set<Int> = [2, 3, 5, 6, 7],
        times: WorkoutTimes = WorkoutTimes(.constant, usual: 1080),
        done: [(UUID, Int)] = [],
        on now: Date,
    ) -> CalendarPlan {
        let finishes = done.map { id, day in
            WorkoutFinish(workoutID: id, startedAt: nov(day, 18), endedAt: nov(day, 19))
        }
        return CalendarPlan(
            upcoming: Subroutine(
                id: UpcomingWorkout.onlySubroutine,
                trainingDays: days,
                order: [push, pull, legs],
                seed: 1,
                times: times,
            ).upcoming(
                finishes: finishes,
                now: now,
                calendar: calendar,
                minutes: { minutes[$0] ?? 0 },
                name: { names[$0] ?? "" },
            ),
            trainedAt: Set(finishes.map(\.startedAt)),
        )
    }

    private static func changes(_ placed: [PlacedEvent], to plan: CalendarPlan) -> CalendarChanges {
        CalendarChanges(from: placed, to: plan, calendar: calendar)
    }

    private static func id(_ local: String) -> EventID {
        EventID(local: local, external: "\(local) on the server")
    }

    /// The events once `changes` are made to `placed`.
    private static func placed(
        _ placed: [PlacedEvent] = [],
        with changes: CalendarChanges,
    ) -> [PlacedEvent] {
        let changed = Dictionary(uniqueKeysWithValues: changes.changed.map { ($0.id, $0.event) })
        return placed.filter { !changes.removed.contains($0.id) }.map {
            PlacedEvent(
                id: $0.id,
                event: changed[$0.id] ?? $0.event,
                subroutineID: $0.subroutineID,
            )
        } + changes.added.map {
            PlacedEvent(
                id: id(UUID().uuidString), event: $0.event, subroutineID: $0.subroutineID,
            )
        }
    }

    private static func lines(_ placed: [PlacedEvent]) -> [String] {
        placed.map(\.event).sorted { $0.startsAt < $1.startsAt }.map {
            "\($0.title) \(calendar.component(.day, from: $0.startsAt))"
        }
    }

    private let monday = Self.placed(with: Self.changes([], to: Self.plan(on: Self.nov(23))))

    @Test("Two weeks of events, each named for its workout and as long as its estimate")
    func plan() {
        #expect(Self.lines(monday) == [
            "Push 23", "Pull 24", "Legs 26", "Push 27", "Pull 28",
            "Legs 30", "Push 1", "Pull 3", "Legs 4", "Push 5",
        ])
        // 45 minutes stays, 50 rounds up to an hour, and the shortest is 15.
        #expect(monday.prefix(3).map(\.event) == [
            CalendarEvent(title: "Push", startsAt: Self.nov(23, 18), endsAt: Self.nov(23, 18, 45)),
            CalendarEvent(title: "Pull", startsAt: Self.nov(24, 18), endsAt: Self.nov(24, 19)),
            CalendarEvent(title: "Legs", startsAt: Self.nov(26, 18), endsAt: Self.nov(26, 18, 15)),
        ])
    }

    @Test("Nothing is written where the calendar is right already, later the same day too")
    func unchanged() {
        #expect(Self.changes(monday, to: Self.plan(on: Self.nov(23))).isEmpty)
        // 6:00 PM has passed, and the day isn't over.
        #expect(Self.changes(monday, to: Self.plan(on: Self.nov(23, 23))).isEmpty)
    }

    @Test("A miss takes the missed day's event away and moves the rest along")
    func miss() {
        let changes = Self.changes(monday, to: Self.plan(on: Self.nov(24)))
        #expect(changes.removed == [monday[0].id])
        #expect(changes.changed.count == 9)
        // Two weeks reach a day further.
        #expect(changes.added.map(\.event.startsAt) == [Self.nov(37, 18)])
        #expect(Self.lines(Self.placed(monday, with: changes)).prefix(3)
            == ["Push 24", "Pull 26", "Legs 27"])
    }

    @Test("A workout done keeps its day's event, that day and after, and moves none")
    func finish() {
        let done = [(Self.push, 23)]
        #expect(Self.changes(monday, to: Self.plan(done: done, on: Self.nov(23, 20))).isEmpty)
        let after = Self.changes(monday, to: Self.plan(done: done, on: Self.nov(24)))
        #expect(after.removed.isEmpty && after.changed.isEmpty)
        // Two weeks reach a day further.
        #expect(after.added.map(\.event.title) == ["Pull"])
        #expect(after.added.map(\.event.startsAt) == [Self.nov(37, 18)])
    }

    @Test("A day done after a miss stays, and the missed one goes")
    func finishAfterMiss() {
        let missed = Self.placed(
            monday,
            with: Self.changes(monday, to: Self.plan(on: Self.nov(24))),
        )
        let after = Self.placed(missed, with: Self.changes(
            missed,
            to: Self.plan(done: [(Self.push, 24)], on: Self.nov(27)),
        ))
        // Thursday's Pull was missed too.
        #expect(Self.lines(after).prefix(3) == ["Push 24", "Pull 27", "Legs 28"])
    }

    @Test("Other days, another time, and no days")
    func edits() {
        let now = Self.nov(23)
        let mondays = Self.changes(monday, to: Self.plan(days: [2], on: now))
        #expect(Self.lines(Self.placed(monday, with: mondays)) == ["Push 23", "Pull 30"])
        let morning = Self.changes(
            monday,
            to: Self.plan(times: WorkoutTimes(.constant, usual: 420), on: now),
        )
        #expect(morning.added.isEmpty && morning.removed.isEmpty)
        #expect(morning.changed.map(\.id) == monday.map(\.id))
        #expect(morning.changed.first?.event.startsAt == Self.nov(23, 7))
        // A day done keeps its event with no training days too.
        let none = Self.changes(
            monday,
            to: Self.plan(days: [], done: [(Self.push, 23)], on: now),
        )
        #expect(Self.lines(Self.placed(monday, with: none)) == ["Push 23"])
    }

    @Test("Its own events are known by the ids kept, a copy beside one by neither of its ids")
    func own() {
        let first = monday[0]
        let copy = PlacedEvent(
            id: EventID(local: "copy", external: first.id.external), event: first.event,
        )
        let added = PlacedEvent(id: Self.id("added"), event: first.event)
        let unsent = PlacedEvent(id: EventID(local: "unsent", external: nil), event: first.event)
        #expect([first].own(among: [copy, added, unsent, first]) == [first])
        // Its local id lost, the external one tells, and whose workout it is comes along.
        let synced = PlacedEvent(
            id: EventID(local: "synced", external: first.id.external), event: first.event,
        )
        #expect([first].own(among: [added, unsent, synced]) == [PlacedEvent(
            id: synced.id, event: first.event, subroutineID: UpcomingWorkout.onlySubroutine,
        )])
        // Made to repeat, it is the person's.
        let times = [23, 24].map {
            PlacedEvent(
                id: first.id,
                event: CalendarEvent(
                    title: "Push", startsAt: Self.nov($0, 18), endsAt: Self.nov($0, 19),
                ),
                repeats: true,
            )
        }
        #expect([first].own(among: times).isEmpty)
    }

    @Test("An event deleted in Calendar is forgotten once its day is past, and no sooner")
    func forgotten() {
        let own = Array(monday.dropFirst(3))
        let changes = CalendarChanges(
            changed: [CalendarChanges.Change(id: own[0].id, event: monday[0].event)],
            removed: [own[1].id],
        )
        // Monday's, Tuesday's, and Thursday's are gone from Calendar, and it is Wednesday.
        let kept = monday.updated(
            own: own,
            by: changes,
            clearing: DateInterval(start: Self.nov(1), end: Self.nov(25, 0)),
        )
        #expect(kept.map(\.id) == [monday[2].id, own[0].id] + own.dropFirst(2).map(\.id))
        #expect(kept[1].event == monday[0].event)
    }

    @Test("A subroutine's second event in a day goes")
    func twin() {
        let twin = PlacedEvent(
            id: Self.id("twin"),
            event: monday[1].event,
            subroutineID: UpcomingWorkout.onlySubroutine,
        )
        let changes = Self.changes([twin] + monday, to: Self.plan(on: Self.nov(23)))
        #expect(changes.added.isEmpty && changes.changed.isEmpty)
        #expect(changes.removed == [monday[1].id])
    }

    @Test("Accounts are tried iCloud first, then the default's, the others, and the phone's own")
    func accounts() {
        let accounts = [
            CalendarAccount(id: "phone", kind: .local, isDefault: false),
            CalendarAccount(id: "home", kind: .other, isDefault: false),
            CalendarAccount(id: "work", kind: .other, isDefault: true),
            CalendarAccount(id: "iCloud", kind: .iCloud, isDefault: false),
        ]
        #expect(CalendarAccount.inOrder(accounts).map(\.id) == ["iCloud", "work", "home", "phone"])
    }
}
