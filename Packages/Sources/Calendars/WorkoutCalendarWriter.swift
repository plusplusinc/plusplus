import Foundation

/// Keeps the app's own calendar, "PlusPlus", to a plan, and deletes it. It never changes or deletes
/// an event it didn't write, nor a calendar it didn't make: it knows both only by the ids this
/// install kept, and what it can't be sure of it leaves alone. So after a reinstall it makes a
/// second calendar.
public struct WorkoutCalendarWriter: Sendable {
    public static let title = "PlusPlus"

    private let client: CalendarClient
    /// For its days and years.
    private let calendar: Calendar

    public init(client: CalendarClient, calendar: Calendar = .current) {
        self.client = client
        self.calendar = calendar
    }

    /// Where the calendar for a plan is.
    public enum Place: Equatable, Sendable {
        case found(String)
        /// None is made until there is an event for it.
        case notNeeded
        /// It was made and isn't there now: the person deleted it, or the phone is still syncing.
        case missing
        /// No account takes one.
        case refused
    }

    /// Finds the calendar for `plan`, making it where there is an event for it and none was made
    /// before (`id` is nil), or, with `makesAnother`, where that one is missing.
    /// Its id is to be kept before `write` is called: new and still empty, the calendar can be
    /// found by nothing else. `written` is the events this install wrote.
    public func place(
        for plan: CalendarPlan,
        id: String?,
        makesAnother: Bool,
        written: [PlacedEvent],
        now: Date,
    ) async -> Place {
        if let found = await find(id, written: written, now: now) {
            return .found(found)
        }
        guard id == nil || makesAnother else { return .missing }
        guard !plan.upcoming.isEmpty else { return .notNeeded }
        return await make().map(Place.found) ?? .refused
    }

    /// Brings the app's events in the calendar with an id to `plan`. `keep` takes `written` as it
    /// is to be kept: before the events added are saved, with their ids, so the app closed right
    /// after still knows them for its own, and once all is done.
    public func write(
        _ plan: CalendarPlan,
        in id: String,
        written: [PlacedEvent],
        now: Date,
        keep: @escaping @Sendable ([PlacedEvent]) async -> Void,
    ) async throws {
        let written = written.marked(plan.first)
        let near = reach(from: now)
        let own = await written.own(among: client.events(id, near))
        let changes = CalendarChanges(from: own, to: plan, calendar: calendar)
        @Sendable func placed(_ ids: [EventID]) -> [PlacedEvent] {
            zip(ids, changes.added).map {
                PlacedEvent(id: $0, event: $1.event, subroutineID: $1.subroutineID)
            }
        }
        var added: [EventID] = []
        if !changes.isEmpty {
            do {
                added = try await client.change(id, changes) { await keep(written + placed($0)) }
            } catch {
                await keep(written)
                throw error
            }
        }
        let past = DateInterval(start: near.start, end: calendar.startOfDay(for: now))
        await keep(written.updated(own: own, by: changes, clearing: past) + placed(added))
    }

    /// The calendar with an id as it is now, read back after a write: nil unless every workout
    /// coming in `plan` has its event in it, among those this install wrote.
    public func saved(
        _ plan: CalendarPlan,
        in id: String,
        written: [PlacedEvent],
        now: Date,
    ) async -> ListedCalendar? {
        let own = await written.own(among: client.events(id, reach(from: now)))
        // By its subroutine too, or one of two at the same time would do for both.
        guard plan.upcoming.allSatisfy({ workout in
            own.contains {
                $0.event.startsAt == workout.startsAt && $0.subroutineID == workout.subroutineID
            }
        }) else { return nil }
        return await client.calendars().first { $0.id == id }
    }

    /// Deletes the calendar, or, where anything else is in it, only the app's events. False where
    /// the calendar isn't found, so it is still to be deleted.
    public func remove(
        _ id: String,
        written: [PlacedEvent],
        now: Date,
    ) async throws -> Bool {
        guard let found = await find(id, written: written, now: now) else {
            return false
        }
        let placed = await everything(in: found, now: now)
        let own = written.own(among: placed)
        if own.count == placed.count {
            try await client.removeCalendar(found)
        } else if !own.isEmpty {
            _ = try await client.change(found, CalendarChanges(removed: own.map(\.id))) { _ in }
        }
        return true
    }

    /// The calendar with the id kept, or, as a full sync or a new phone changes that id, the one
    /// that holds events this install wrote and nothing else. The person can move the app's events
    /// into a calendar of their own and delete the app's, so one with anything else in it, with
    /// another title, or beside a second such calendar is left alone.
    private func find(
        _ id: String?,
        written: [PlacedEvent],
        now: Date,
    ) async -> String? {
        let listed = await client.calendars().filter(\.isEditable)
        if let id, listed.contains(where: { $0.id == id }) {
            return id
        }
        guard !written.isEmpty else { return nil }
        var matches: [String] = []
        for candidate in listed where candidate.title == Self.title {
            let placed = await everything(in: candidate.id, now: now)
            if !placed.isEmpty, written.own(among: placed).count == placed.count {
                matches.append(candidate.id)
            }
        }
        return matches.count == 1 ? matches.first : nil
    }

    /// The events in a calendar, fifty years either way: EventKit reads only by dates.
    private func everything(
        in id: String,
        now: Date,
    ) async -> [PlacedEvent] {
        var placed: [PlacedEvent] = []
        for years in stride(from: -48, through: 48, by: 4) {
            let middle = calendar.date(byAdding: .year, value: years, to: now) ?? now
            placed += await client.events(id, reach(from: middle))
        }
        return placed
    }

    /// Makes the calendar in the first account that takes it. An account can refuse, and one
    /// that seems to take it can drop it or let nothing be written in it, so it is made only once
    /// it is listed and can be changed.
    private func make() async -> String? {
        for account in await CalendarAccount.inOrder(client.accounts()) {
            guard let id = try? await client.make(Self.title, account.id),
                  let made = await client.calendars().first(where: { $0.id == id })
            else { continue }
            if made.isEditable {
                return id
            }
            // Just made, and empty.
            try? await client.removeCalendar(id)
        }
        return nil
    }

    /// Two years either side of `now`: as far as EventKit reads at once.
    private func reach(from now: Date) -> DateInterval {
        let start = calendar.date(byAdding: .year, value: -2, to: now) ?? now
        let end = calendar.date(byAdding: .year, value: 2, to: now) ?? now
        return DateInterval(start: start, end: end)
    }
}
