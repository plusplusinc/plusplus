import Calendars
import Foundation
import Synchronization

/// A phone's calendars, held in memory: its accounts, which may refuse a new calendar or drop it,
/// and each calendar with its events. It counts what is written, and to which calendar.
final class FakeCalendars: Sendable {
    struct Refused: Error { }

    struct Held {
        var title: String
        var color = CalendarColor.made
        var account = "phone"
        var isEditable = true
        var events: [PlacedEvent] = []
    }

    struct Phone {
        var calendars: [String: Held] = [:]
        var accounts = [CalendarAccount(id: "iCloud", kind: .iCloud, isDefault: true)]
        /// Accounts that refuse a new calendar, those that take one and drop it, and those that
        /// let nothing be written in it.
        var refusing: Set<String> = []
        var dropping: Set<String> = []
        var locking: Set<String> = []
        /// Each calendar written to or deleted, in order.
        var touched: [String] = []
        /// Each set of changes made.
        var changes: [CalendarChanges] = []
        var made = 0
        var failsNext = false
        /// Whether a write seems to work and adds nothing.
        var losesAdded = false
        var nextEvent = 0
    }

    let access: Mutex<CalendarAccess>
    /// What iOS's prompt is answered with.
    let answer = Mutex(CalendarAccess.allowed)
    let asks = Mutex(0)
    let phone = Mutex(Phone())
    /// Run as each set of changes is under way, before it is made or refused.
    let whenChanging = Mutex<(@Sendable () async -> Void)?>(nil)

    init(_ access: CalendarAccess) {
        self.access = Mutex(access)
    }

    /// The calendars titled as the app's is.
    var ours: [Held] {
        phone.withLock { $0.calendars.values.filter { $0.title == "PlusPlus" } }
    }

    /// The titles in the app's one calendar, by when they start; nil with no such calendar.
    var titles: [String]? {
        ours.first?.events.map(\.event).sorted { $0.startsAt < $1.startsAt }.map(\.title)
    }

    /// As a full sync does: the calendar and its events get new local ids.
    func resync(_ id: String, as new: String) {
        phone.withLock { phone in
            guard var held = phone.calendars.removeValue(forKey: id) else { return }
            held.events = held.events.map {
                PlacedEvent(
                    id: EventID(local: "\(new) \($0.id.local)", external: $0.id.external),
                    event: $0.event,
                )
            }
            phone.calendars[new] = held
        }
    }

    private nonisolated func change(
        _ id: String,
        _ changes: CalendarChanges,
        adding: CalendarClient.Adding,
    ) async throws -> [EventID] {
        let ids = phone.withLock { phone in
            changes.added.map { _ in
                phone.nextEvent += 1
                return EventID(
                    local: "event \(phone.nextEvent)", external: "server \(phone.nextEvent)",
                )
            }
        }
        await adding(ids)
        await whenChanging.withLock { $0 }?()
        return try phone.withLock { phone in
            guard !phone.failsNext else {
                phone.failsNext = false
                throw Refused()
            }
            guard var held = phone.calendars[id] else { throw Refused() }
            held.events.removeAll { changes.removed.contains($0.id) }
            for change in changes.changed {
                held.events.removeAll { $0.id == change.id }
                held.events.append(PlacedEvent(id: change.id, event: change.event))
            }
            if !phone.losesAdded {
                held.events += zip(ids, changes.added)
                    .map { PlacedEvent(id: $0, event: $1.event) }
            }
            phone.calendars[id] = held
            phone.touched.append(id)
            phone.changes.append(changes)
            return ids
        }
    }

    var client: CalendarClient {
        CalendarClient(
            access: { self.access.withLock { $0 } },
            ask: {
                self.asks.withLock { $0 += 1 }
                let answer = self.answer.withLock { $0 }
                self.access.withLock { $0 = answer }
            },
            calendars: {
                self.phone.withLock { phone in
                    phone.calendars.map {
                        ListedCalendar(
                            id: $0.key,
                            title: $0.value.title,
                            color: $0.value.color,
                            isEditable: $0.value.isEditable,
                        )
                    }
                }
            },
            accounts: { self.phone.withLock { $0.accounts } },
            make: { title, account in
                try self.phone.withLock { phone in
                    guard !phone.refusing.contains(account) else { throw Refused() }
                    phone.made += 1
                    let id = "made \(phone.made)"
                    if !phone.dropping.contains(account) {
                        phone.calendars[id] = Held(
                            title: title,
                            account: account,
                            isEditable: !phone.locking.contains(account),
                        )
                    }
                    return id
                }
            },
            events: { id, stretch in
                self.phone.withLock { phone in
                    (phone.calendars[id]?.events ?? []).filter {
                        stretch.contains($0.event.startsAt)
                    }
                }
            },
            change: { try await self.change($0, $1, adding: $2) },
            removeCalendar: { id in
                try self.phone.withLock { phone in
                    guard !phone.failsNext else {
                        phone.failsNext = false
                        throw Refused()
                    }
                    phone.calendars[id] = nil
                    phone.touched.append(id)
                }
            },
        )
    }
}
