import Foundation

/// Keeps the app's own calendar, "PlusPlus", to a plan, and deletes it. It never changes or deletes
/// an event it didn't write, nor a calendar it didn't make: it knows both only by the ids this
/// install kept, and what it can't be sure of it leaves alone. So after a reinstall it makes a
/// second calendar.
public struct WorkoutCalendarWriter: Sendable {
    public static let title = "PlusPlus"

    private let client: CalendarClient

    public init(client: CalendarClient) {
        self.client = client
    }

    /// Where the calendar for a plan is.
    public enum Place: Equatable, Sendable {
        case found(String)
        /// None is made until there is an event for it.
        case notNeeded
        /// It was there and the person deleted it, or no account takes one.
        case gone
    }

    /// Finds the calendar for `plan`, making it where `id` is nil and there is an event for it.
    /// Its id is to be kept before `write` is called: new and still empty, the calendar can be
    /// found by nothing else. `written` is the events this install wrote.
    public func place(
        for plan: CalendarPlan,
        id: String?,
        written: [EventID],
        now: Date,
        calendar: Calendar,
    ) async -> Place {
        if let found = await find(id, written: written, now: now, calendar: calendar) {
            return .found(found)
        }
        guard id == nil else { return .gone }
        guard !plan.upcoming.isEmpty else { return .notNeeded }
        return await make().map(Place.found) ?? .gone
    }

    /// Brings the app's events in the calendar with an id to `plan`, and returns `written` as it
    /// is after that, to be kept.
    public func write(
        _ plan: CalendarPlan,
        in id: String,
        written: [EventID],
        now: Date,
        calendar: Calendar,
    ) async throws -> [EventID] {
        let own = await written.own(
            among: client.events(id, Self.reach(from: now, calendar: calendar)),
        )
        let changes = CalendarChanges(from: own, to: plan, calendar: calendar)
        let added = changes.isEmpty ? [] : try await client.change(id, changes)
        return written.updated(own: own, removed: changes.removed, added: added)
    }

    /// Deletes the calendar, or, where anything else is in it, only the app's events. Returns
    /// what is left of `written`: all of it where the calendar isn't found.
    public func remove(
        _ id: String,
        written: [EventID],
        now: Date,
        calendar: Calendar,
    ) async throws -> [EventID] {
        guard let found = await find(id, written: written, now: now, calendar: calendar) else {
            return written
        }
        let placed = await everything(in: found, now: now, calendar: calendar)
        let own = written.own(among: placed)
        if own.count == placed.count {
            try await client.removeCalendar(found)
        } else if !own.isEmpty {
            _ = try await client.change(found, CalendarChanges(removed: own.map(\.id)))
        }
        return []
    }

    /// The calendar with the id kept, or, as a full sync or a new phone changes that id, the one
    /// that holds events this install wrote and nothing else. The person can move the app's events
    /// into a calendar of their own and delete the app's, so one with anything else in it, with
    /// another title, or beside a second such calendar is left alone.
    private func find(
        _ id: String?,
        written: [EventID],
        now: Date,
        calendar: Calendar,
    ) async -> String? {
        let listed = await client.calendars().filter(\.isEditable)
        if let id, listed.contains(where: { $0.id == id }) {
            return id
        }
        guard !written.isEmpty else { return nil }
        var matches: [String] = []
        for candidate in listed where candidate.title == Self.title {
            let placed = await everything(in: candidate.id, now: now, calendar: calendar)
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
        calendar: Calendar,
    ) async -> [PlacedEvent] {
        var placed: [PlacedEvent] = []
        for years in stride(from: -48, through: 48, by: 4) {
            let middle = calendar.date(byAdding: .year, value: years, to: now) ?? now
            placed += await client.events(id, Self.reach(from: middle, calendar: calendar))
        }
        return placed
    }

    /// Makes the calendar in the first account that takes it. An account can refuse, and one
    /// that seems to take it can drop it, so it is made only once it is listed.
    private func make() async -> String? {
        for account in await CalendarAccount.inOrder(client.accounts()) {
            guard let id = try? await client.make(Self.title, account.id),
                  await client.calendars().contains(where: { $0.id == id })
            else { continue }
            return id
        }
        return nil
    }

    /// Two years either side of `now`: as far as EventKit reads at once.
    private static func reach(from now: Date, calendar: Calendar) -> DateInterval {
        let start = calendar.date(byAdding: .year, value: -2, to: now) ?? now
        let end = calendar.date(byAdding: .year, value: 2, to: now) ?? now
        return DateInterval(start: start, end: end)
    }
}
