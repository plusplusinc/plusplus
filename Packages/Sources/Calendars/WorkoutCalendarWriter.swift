import Foundation

/// Keeps the app's own calendar, "PlusPlus", to a plan, and deletes it. Every write goes to that
/// calendar, found by the id kept from when it was made, or, with that id lost, by its title and
/// an event in it the app made: EventKit's ids don't outlive a full sync, nor the app's a
/// reinstall. One with the title alone may be the person's own, so it is left alone.
public struct WorkoutCalendarWriter: Sendable {
    public static let title = "PlusPlus"

    private let client: CalendarClient

    public init(client: CalendarClient) {
        self.client = client
    }

    /// Where a write left the calendar.
    public enum Outcome: Equatable, Sendable {
        /// It holds the plan, under this id; nil while the plan has given it nothing to hold, and
        /// so none is made.
        case kept(String?)
        /// It was there and the person deleted it, or no account takes one.
        case gone
    }

    /// Brings the calendar to `plan`, making it where `id` is nil and there is an event for it.
    public func write(
        _ plan: CalendarPlan,
        in id: String?,
        now: Date,
        calendar: Calendar,
    ) async throws -> Outcome {
        var found = await find(id, now: now, calendar: calendar)
        if found == nil {
            guard id == nil else { return .gone }
            guard !plan.upcoming.isEmpty else { return .kept(nil) }
            found = await make()
        }
        guard let found else { return .gone }
        let changes = await CalendarChanges(
            from: client.events(found, Self.reach(from: now, calendar: calendar)),
            to: plan,
            calendar: calendar,
        )
        if !changes.isEmpty {
            try await client.change(found, changes)
        }
        return .kept(found)
    }

    /// Deletes the calendar, or, where the person has put events of their own in it, only the
    /// app's.
    public func remove(_ id: String, now: Date, calendar: Calendar) async throws {
        guard let found = await find(id, now: now, calendar: calendar) else { return }
        let placed = await client.events(found, Self.reach(from: now, calendar: calendar))
        if placed.allSatisfy(\.isOurs) {
            try await client.removeCalendar(found)
        } else {
            try await client.change(
                found,
                CalendarChanges(removed: placed.filter(\.isOurs).map(\.id)),
            )
        }
    }

    private func find(_ id: String?, now: Date, calendar: Calendar) async -> String? {
        let listed = await client.calendars().filter(\.isEditable)
        if let id, listed.contains(where: { $0.id == id }) {
            return id
        }
        for candidate in listed where candidate.title == Self.title {
            let placed = await client.events(
                candidate.id,
                Self.reach(from: now, calendar: calendar),
            )
            if placed.contains(where: \.isOurs) {
                return candidate.id
            }
        }
        return nil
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
