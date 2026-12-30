// EventKit on the Watch can't save a calendar, and the Watch app keeps none.
#if !os(watchOS)
import CoreGraphics
import EventKit

extension CalendarClient {
    /// The phone's calendars.
    public static let live: Self = {
        let events = EventStore()
        return Self(
            access: {
                switch EKEventStore.authorizationStatus(for: .event) {
                case .notDetermined: .notAsked
                case .fullAccess: .allowed
                default: .refused
                }
            },
            ask: { try await events.ask() },
            calendars: { await events.calendars() },
            accounts: { await events.accounts() },
            make: { try await events.make($0, in: $1) },
            events: { await events.events(in: $0, over: $1) },
            change: { try await events.change($0, $1, adding: $2) },
            removeCalendar: { try await events.remove($0) },
        )
    }()
}

extension CalendarColor {
    /// The app's green for one that can't be told in sRGB, which no calendar's should be.
    fileprivate init(_ color: CGColor?) {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let parts = color?.converted(to: space, intent: .defaultIntent, options: nil)?
                  .components,
              parts.count >= 3
        else {
            self = .made
            return
        }
        self.init(red: parts[0], green: parts[1], blue: parts[2])
    }
}

/// Holds the one event store: its objects can't leave it, nor its reads run on the main actor.
private actor EventStore {
    struct Missing: Error { }

    private lazy var store = EKEventStore()

    func ask() async throws {
        // The completion form: the async one would send the store out of the actor.
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, any Error>) in
            store.requestFullAccessToEvents { _, error in
                if let error {
                    done.resume(throwing: error)
                } else {
                    done.resume()
                }
            }
        }
        // It read nothing before it was allowed, and would go on holding that.
        store.reset()
    }

    func calendars() -> [ListedCalendar] {
        store.calendars(for: .event).map {
            ListedCalendar(
                id: $0.calendarIdentifier,
                title: $0.title,
                color: CalendarColor($0.cgColor),
                isEditable: $0.allowsContentModifications && !$0.isImmutable && !$0.isSubscribed,
            )
        }
    }

    func accounts() -> [CalendarAccount] {
        let main = store.defaultCalendarForNewEvents?.source?.sourceIdentifier
        return store.sources.filter { !$0.isDelegate }.compactMap { source in
            let kind: CalendarAccount.Kind? = switch source.sourceType {
            case .local: .local
            // EventKit has no type for iCloud apart from its account's name.
            case .calDAV: source.title == "iCloud" ? .iCloud : .other
            case .mobileMe: .iCloud
            case .exchange: .other
            default: nil
            }
            return kind.map {
                CalendarAccount(
                    id: source.sourceIdentifier,
                    kind: $0,
                    isDefault: source.sourceIdentifier == main,
                )
            }
        }
    }

    func make(_ title: String, in account: String) throws -> String {
        guard let source = store.source(withIdentifier: account) else { throw Missing() }
        let calendar = EKCalendar(for: .event, eventStore: store)
        calendar.title = title
        let color = CalendarColor.made
        calendar.cgColor = CGColor(
            srgbRed: color.red,
            green: color.green,
            blue: color.blue,
            alpha: 1,
        )
        calendar.source = source
        do {
            try store.saveCalendar(calendar, commit: true)
        } catch {
            store.reset()
            throw error
        }
        return calendar.calendarIdentifier
    }

    func events(in id: String, over stretch: DateInterval) -> [PlacedEvent] {
        // With no calendar to name, the predicate would read every one.
        guard let calendar = store.calendar(withIdentifier: id) else { return [] }
        return store.events(matching: store.predicateForEvents(
            withStart: stretch.start,
            end: stretch.end,
            calendars: [calendar],
        )).map { event in
            PlacedEvent(
                id: Self.id(of: event),
                event: CalendarEvent(
                    title: event.title ?? "",
                    startsAt: event.startDate,
                    endsAt: event.endDate,
                ),
                // One time changed apart from the rest is detached.
                repeats: event.hasRecurrenceRules || event.isDetached,
            )
        }
    }

    /// All of `changes`, or none; returns the added events' ids. An event has them once it is
    /// created, so `adding` gets them before the commit.
    func change(
        _ id: String,
        _ changes: CalendarChanges,
        adding: CalendarClient.Adding,
    ) async throws -> [EventID] {
        guard let calendar = store.calendar(withIdentifier: id) else { throw Missing() }
        do {
            for removed in changes.removed {
                if let event = event(removed, in: id) {
                    try store.remove(event, span: .thisEvent, commit: false)
                }
            }
            for change in changes.changed {
                if let event = event(change.id, in: id) {
                    try save(change.event, as: event)
                }
            }
            let added = try changes.added.map { planned in
                let event = EKEvent(eventStore: store)
                event.calendar = calendar
                try save(planned.event, as: event)
                return event
            }
            if !added.isEmpty {
                await adding(added.map(Self.id))
            }
            try store.commit()
            return added.map(Self.id)
        } catch {
            store.reset()
            throw error
        }
    }

    func remove(_ id: String) throws {
        guard let calendar = store.calendar(withIdentifier: id) else { return }
        do {
            try store.removeCalendar(calendar, commit: true)
        } catch {
            store.reset()
            throw error
        }
    }

    private func save(_ planned: CalendarEvent, as event: EKEvent) throws {
        event.title = planned.title
        event.startDate = planned.startsAt
        event.endDate = planned.endsAt
        // At its time on the clock wherever the person is, as the times are (`WorkoutTimes`).
        event.timeZone = nil
        try store.save(event, span: .thisEvent, commit: false)
    }

    /// The event with an id, only if it is still in the calendar `id`: the person may have moved
    /// it since it was read.
    private func event(_ event: EventID, in id: String) -> EKEvent? {
        (store.calendarItem(withIdentifier: event.local) as? EKEvent).flatMap {
            $0.calendar?.calendarIdentifier == id ? $0 : nil
        }
    }

    private static func id(of event: EKEvent) -> EventID {
        EventID(
            local: event.calendarItemIdentifier,
            external: event.calendarItemExternalIdentifier,
        )
    }
}
#endif
