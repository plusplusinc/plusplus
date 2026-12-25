import Foundation
import WorkoutStore

/// A coming workout as its event in the calendar.
public struct CalendarEvent: Codable, Equatable, Sendable {
    public let title: String
    public let startsAt: Date
    public let endsAt: Date

    public init(title: String, startsAt: Date, endsAt: Date) {
        self.title = title
        self.startsAt = startsAt
        self.endsAt = endsAt
    }

    /// `workout`'s, named for it and as long as its estimate, rounded up to 15 minutes.
    init(_ workout: UpcomingWorkout) {
        let quarters = max(1, (workout.minutes + 14) / 15)
        self.init(
            title: workout.name,
            startsAt: workout.startsAt,
            endsAt: workout.startsAt.addingTimeInterval(Double(quarters * 15 * 60)),
        )
    }
}

/// An event's two ids. The local one is this phone's alone, and a full sync loses it. The external
/// one is the account's, the same on every phone: it outlives that sync, but Exchange may change
/// it, and an event moved or imported into another calendar can carry it there.
public struct EventID: Codable, Hashable, Sendable {
    public let local: String
    public let external: String?

    public init(local: String, external: String?) {
        self.local = local
        self.external = external
    }
}

/// An event in a calendar, the app's or the person's, as the phone has it.
public struct PlacedEvent: Codable, Equatable, Sendable {
    public let id: EventID
    public let event: CalendarEvent
    /// Whether it is one time of an event that repeats. All of them share its ids.
    public let repeats: Bool

    public init(id: EventID, event: CalendarEvent, repeats: Bool = false) {
        self.id = id
        self.event = event
        self.repeats = repeats
    }
}

/// The events this install wrote, kept as it writes them: the one way it knows its own. Nothing
/// an event says counts, as a copy, or another person's app, says the same.
extension [PlacedEvent] {
    /// Those of `placed` that are these. An external id counts only for one whose local id is
    /// gone, so a copy beside the original is the person's. So is one that repeats: the app's
    /// don't, so the person set that up.
    func own(among placed: [PlacedEvent]) -> [PlacedEvent] {
        let locals = Set(map(\.id.local))
        let there = Set(placed.map(\.id.local))
        let externals = Set(filter { !there.contains($0.id.local) }.compactMap(\.id.external))
        return placed.filter {
            !$0.repeats
                && (locals.contains($0.id.local)
                    || $0.id.external.map(externals.contains) == true)
        }
    }

    /// These once `own`, those found of them, have had `changes` made, with their ids as they are
    /// now. One not found is cleared if its time was in `past`. Any other stays: a sync may still
    /// bring it, or it is too far back to have been read.
    func updated(
        own: [PlacedEvent],
        by changes: CalendarChanges,
        clearing past: DateInterval,
    ) -> [PlacedEvent] {
        let locals = Set(own.map(\.id.local))
        let externals = Set(own.compactMap(\.id.external))
        let unseen = filter {
            !locals.contains($0.id.local) && $0.id.external.map(externals.contains) != true
                && !past.contains($0.event.startsAt)
        }
        let removed = Set(changes.removed)
        let changed = Dictionary(
            changes.changed.map { ($0.id, $0.event) },
            uniquingKeysWith: { $1 },
        )
        return unseen + own.filter { !removed.contains($0.id) }.map {
            PlacedEvent(id: $0.id, event: changed[$0.id] ?? $0.event)
        }
    }
}

/// What the calendar should hold: the workouts coming, and the days whose event stays though
/// its workout is no longer coming, as it was done.
public struct CalendarPlan: Equatable, Sendable {
    public let upcoming: [UpcomingWorkout]
    /// When each finished workout began, and the one in progress.
    public let trainedAt: Set<Date>

    public init(upcoming: [UpcomingWorkout], trainedAt: Set<Date>) {
        self.upcoming = upcoming
        self.trainedAt = trainedAt
    }
}

/// The fewest changes that bring the app's events to a plan, so an event that is right already
/// is never written again.
public struct CalendarChanges: Equatable, Sendable {
    public struct Change: Equatable, Sendable {
        public let id: EventID
        public let event: CalendarEvent

        public init(id: EventID, event: CalendarEvent) {
            self.id = id
            self.event = event
        }
    }

    public var added: [CalendarEvent] = []
    public var changed: [Change] = []
    public var removed: [EventID] = []

    public init(added: [CalendarEvent] = [], changed: [Change] = [], removed: [EventID] = []) {
        self.added = added
        self.changed = changed
        self.removed = removed
    }

    public var isEmpty: Bool {
        added.isEmpty && changed.isEmpty && removed.isEmpty
    }

    /// From `own`, the app's events alone, to `plan`. A day has one event: the workout coming that
    /// day takes over the one there. Of the rest, a day trained keeps its one, and every other
    /// goes, a missed day's too.
    init(from own: [PlacedEvent], to plan: CalendarPlan, calendar: Calendar) {
        self.init()
        var byDay = Dictionary(grouping: own) {
            calendar.startOfDay(for: $0.event.startsAt)
        }
        for event in plan.upcoming.map(CalendarEvent.init) {
            let there = byDay.removeValue(forKey: calendar.startOfDay(for: event.startsAt)) ?? []
            guard let kept = there.first(where: { $0.event == event }) ?? there.first else {
                added.append(event)
                continue
            }
            if kept.event != event {
                changed.append(Change(id: kept.id, event: event))
            }
            removed += there.map(\.id).filter { $0 != kept.id }
        }
        let trained = Set(plan.trainedAt.map(calendar.startOfDay))
        for (day, there) in byDay.sorted(by: { $0.key < $1.key }) {
            removed += there.dropFirst(trained.contains(day) ? 1 : 0).map(\.id)
        }
    }
}
