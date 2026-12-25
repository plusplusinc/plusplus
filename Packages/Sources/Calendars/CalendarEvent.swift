import Foundation
import WorkoutStore

/// A coming workout as its event in the calendar.
public struct CalendarEvent: Equatable, Sendable {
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

/// An event in the app's calendar, as the phone has it.
public struct PlacedEvent: Equatable, Sendable {
    public let id: String
    public let event: CalendarEvent
    /// Whether the app made it (the mark in its notes), not the person, who may add their own to
    /// the same calendar.
    public let isOurs: Bool

    public init(id: String, event: CalendarEvent, isOurs: Bool) {
        self.id = id
        self.event = event
        self.isOurs = isOurs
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
        public let id: String
        public let event: CalendarEvent

        public init(id: String, event: CalendarEvent) {
            self.id = id
            self.event = event
        }
    }

    public var added: [CalendarEvent] = []
    public var changed: [Change] = []
    public var removed: [String] = []

    public init(added: [CalendarEvent] = [], changed: [Change] = [], removed: [String] = []) {
        self.added = added
        self.changed = changed
        self.removed = removed
    }

    public var isEmpty: Bool {
        added.isEmpty && changed.isEmpty && removed.isEmpty
    }

    /// From `placed`, those of the app's making alone, to `plan`. A day has one event: the
    /// workout coming that day takes over the one there. Of the rest, a day trained keeps its
    /// one, and every other goes, a missed day's too.
    init(from placed: [PlacedEvent], to plan: CalendarPlan, calendar: Calendar) {
        self.init()
        var byDay = Dictionary(grouping: placed.filter(\.isOurs)) {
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
