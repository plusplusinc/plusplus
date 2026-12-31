import Foundation
import WorkoutRules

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
    public init(_ workout: UpcomingWorkout) {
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
    /// Whose workout it is, in the record of what this install wrote alone: Calendar isn't told,
    /// so an event read from it has none. Nor has one recorded by a build from before subroutines
    /// (`marked(_:)`).
    public let subroutineID: Subroutine.ID?

    public init(
        id: EventID,
        event: CalendarEvent,
        repeats: Bool = false,
        subroutineID: Subroutine.ID? = nil,
    ) {
        self.id = id
        self.event = event
        self.repeats = repeats
        self.subroutineID = subroutineID
    }
}

/// The events this install wrote, kept as it writes them: the one way it knows its own. Nothing
/// an event says counts, as a copy, or another person's app, says the same.
extension [PlacedEvent] {
    /// Those of `placed` that are these, each with the subroutine it was written for. An external
    /// id counts only for one whose local id is gone, so a copy beside the original is the
    /// person's. So is one that repeats: the app's don't, so the person set that up.
    func own(among placed: [PlacedEvent]) -> [PlacedEvent] {
        let there = Set(placed.map(\.id.local))
        let locals = Dictionary(map { ($0.id.local, $0) }, uniquingKeysWith: { $1 })
        let externals = Dictionary(
            filter { !there.contains($0.id.local) }
                .compactMap { written in written.id.external.map { ($0, written) } },
            uniquingKeysWith: { $1 },
        )
        return placed.filter { !$0.repeats }.compactMap { found in
            let written = locals[found.id.local] ?? found.id.external.flatMap { externals[$0] }
            return written.map {
                PlacedEvent(id: found.id, event: found.event, subroutineID: $0.subroutineID)
            }
        }
    }

    /// These with `first`, the subroutine made first, on each that has none: a build from before
    /// subroutines wrote it, when that one was all there was.
    public func marked(_ first: Subroutine.ID) -> [PlacedEvent] {
        map {
            PlacedEvent(
                id: $0.id,
                event: $0.event,
                repeats: $0.repeats,
                subroutineID: $0.subroutineID ?? first,
            )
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
            PlacedEvent(
                id: $0.id,
                event: changed[$0.id] ?? $0.event,
                subroutineID: $0.subroutineID,
            )
        }
    }
}

/// What the calendar should hold: the workouts coming, and the days whose event stays though
/// its workout is no longer coming, as it was done.
public struct CalendarPlan: Equatable, Sendable {
    /// A workout finished, or in progress.
    public struct Trained: Hashable, Sendable {
        public let startedAt: Date
        /// The subroutine it counts for; nil counts for each (`WorkoutSession.subroutineID`).
        public let subroutineID: Subroutine.ID?

        public init(startedAt: Date, subroutineID: Subroutine.ID?) {
            self.startedAt = startedAt
            self.subroutineID = subroutineID
        }
    }

    public let upcoming: [UpcomingWorkout]
    public let trained: Set<Trained>
    /// The subroutine made first (`Routine.first`), whose events those of a build from before
    /// subroutines are.
    public let first: Subroutine.ID

    public init(upcoming: [UpcomingWorkout], trained: Set<Trained>, first: Subroutine.ID) {
        self.upcoming = upcoming
        self.trained = trained
        self.first = first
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

    /// A new event, and the subroutine to record it for.
    public struct Addition: Equatable, Sendable {
        public let event: CalendarEvent
        public let subroutineID: Subroutine.ID
    }

    public var added: [Addition] = []
    public var changed: [Change] = []
    public var removed: [EventID] = []

    public init(added: [Addition] = [], changed: [Change] = [], removed: [EventID] = []) {
        self.added = added
        self.changed = changed
        self.removed = removed
    }

    public var isEmpty: Bool {
        added.isEmpty && changed.isEmpty && removed.isEmpty
    }

    /// From `own`, the app's events alone, to `plan`. A subroutine has one event a day, and none
    /// touches another's, at the same time too: its workout coming that day takes over the one
    /// there. Of the rest, a day trained keeps its one, and every other goes, a missed day's too.
    init(from own: [PlacedEvent], to plan: CalendarPlan, calendar: Calendar) {
        self.init()
        // Where a subroutine's one event goes; a workout done that counts for each has none.
        struct Slot: Hashable {
            let day: Date
            let subroutineID: Subroutine.ID?
        }
        func slot(_ date: Date, _ subroutine: Subroutine.ID?) -> Slot {
            Slot(day: calendar.startOfDay(for: date), subroutineID: subroutine)
        }
        var bySlot = Dictionary(grouping: own) { slot($0.event.startsAt, $0.subroutineID) }
        var kept: Set<EventID> = []
        for workout in plan.upcoming {
            let event = CalendarEvent(workout)
            let there = bySlot
                .removeValue(forKey: slot(workout.startsAt, workout.subroutineID)) ?? []
            guard let one = there.first(where: { $0.event == event }) ?? there.first else {
                added.append(Addition(event: event, subroutineID: workout.subroutineID))
                continue
            }
            if one.event != event {
                changed.append(Change(id: one.id, event: event))
            }
            kept.insert(one.id)
        }
        let trained = Set(plan.trained.map { slot($0.startedAt, $0.subroutineID) })
        for (slot, there) in bySlot
            where trained.contains(slot) || trained.contains(Slot(day: slot.day, subroutineID: nil))
        {
            kept.formUnion(there.prefix(1).map(\.id))
        }
        removed = own.map(\.id).filter { !kept.contains($0) }
    }
}
