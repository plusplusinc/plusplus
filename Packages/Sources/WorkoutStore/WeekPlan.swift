import Foundation

/// The week planned on Week: the days you train, and the workouts in the order they come up.
/// On each day you train, the next workout in the order is up, and a missed one stays up until
/// it is done (`upNext(finishes:now:calendar:)`). Only these two are stored; what is up is
/// worked out each time from them and the finished workouts.
public struct WeekPlan: Equatable, Sendable {
    /// Calendar weekday numbers, 1 (Sunday) to 7 (Saturday), whatever the week's first day.
    public var trainingDays: Set<Int>
    /// Saved workouts' ids, each at most once, in the order they come up.
    public private(set) var order: [Workout.ID]

    public init(trainingDays: Set<Int> = [], order: [Workout.ID] = []) {
        self.trainingDays = trainingDays.filter { (1 ... 7).contains($0) }
        self.order = []
        for id in order {
            add(id)
        }
    }

    /// Adds `id` at the end of the order, unless it is in it already.
    public mutating func add(_ id: Workout.ID) {
        if !order.contains(id) {
            order.append(id)
        }
    }

    /// Takes `id` out of the order, the rest closing up.
    public mutating func remove(_ id: Workout.ID) {
        order.removeAll { $0 == id }
    }

    /// Moves the workouts at `offsets` to before `destination`, as a list's `onMove` gives them.
    public mutating func move(fromOffsets offsets: IndexSet, toOffset destination: Int) {
        let moving = offsets.sorted().filter(order.indices.contains).map { order[$0] }
        let before = order.prefix(destination).count { !moving.contains($0) }
        order.removeAll { moving.contains($0) }
        order.insert(contentsOf: moving, at: before)
    }

    /// The plan with only the workouts in `kept` in its order: a workout deleted drops out.
    public func keeping(_ kept: Set<Workout.ID>) -> Self {
        Self(trainingDays: trainingDays, order: order.filter(kept.contains))
    }

    /// The workout next in the order, whether it is up today, and since which day; nil with no
    /// workout in the order.
    ///
    /// The next is the one after the latest finished workout that is in the order now, wrapping
    /// from last to first, whichever day it was done and whether or not it was the one up; with
    /// none done, the first. It is up from the first day you train after the day that one
    /// finished, and stays up every day after, a day you train or not, until a workout in the
    /// order is finished. With none done it is up on any day you train, today included, and
    /// otherwise from the next. With no days chosen nothing is ever up.
    public func upNext(finishes: [WorkoutFinish], now: Date, calendar: Calendar) -> UpNext? {
        guard let first = order.first else { return nil }
        let last = finishes
            .filter { order.contains($0.workoutID) }
            .max { $0.endedAt < $1.endedAt }
        // The one after the last done; to have only the one up move the order on, this is
        // where it would change.
        let next = last
            .flatMap { order.firstIndex(of: $0.workoutID) }
            .map { order[(order.index(after: $0)) % order.count] } ?? first
        let today = calendar.startOfDay(for: now)
        let upFrom: Date? = if let last {
            firstTrainingDay(after: calendar.startOfDay(for: last.endedAt), calendar: calendar)
        } else if isTrainingDay(today, calendar: calendar) {
            today
        } else {
            firstTrainingDay(after: today, calendar: calendar)
        }
        let start = order.firstIndex(of: next) ?? 0
        return UpNext(
            workoutID: next,
            upFrom: upFrom,
            isUp: upFrom.map { $0 <= today } ?? false,
            queue: Array(order[start...] + order[..<start]),
        )
    }

    private func isTrainingDay(_ day: Date, calendar: Calendar) -> Bool {
        trainingDays.contains(calendar.component(.weekday, from: day))
    }

    /// The start of the first day you train after `day`'s, within the week after; nil with none.
    private func firstTrainingDay(after day: Date, calendar: Calendar) -> Date? {
        (1 ... 7).lazy
            .compactMap { calendar.date(byAdding: .day, value: $0, to: day) }
            .map { calendar.startOfDay(for: $0) }
            .first { isTrainingDay($0, calendar: calendar) }
    }
}

/// A finished time through a workout, as the week plan reads it: which workout, and when it
/// ended. Finish workout makes one; Discard does not.
public struct WorkoutFinish: Equatable, Sendable {
    public let workoutID: Workout.ID
    public let endedAt: Date

    public init(workoutID: Workout.ID, endedAt: Date) {
        self.workoutID = workoutID
        self.endedAt = endedAt
    }
}

extension WorkoutLog {
    /// Each finished workout, as the week plan reads it.
    public var finishes: [WorkoutFinish] {
        workoutSessions.compactMap { workoutSession in
            workoutSession.endedAt.map {
                WorkoutFinish(workoutID: workoutSession.workoutID, endedAt: $0)
            }
        }
    }
}

/// The workout next in the week's order (`WeekPlan.upNext(finishes:now:calendar:)`).
public struct UpNext: Equatable, Sendable {
    public let workoutID: Workout.ID
    /// The start of the first day it is up; nil when no days are chosen.
    public let upFrom: Date?
    /// Whether it is up today: its first day has come.
    public let isUp: Bool
    /// The whole order once, starting from this one, for "Next: Pull, then Legs, then Push".
    public let queue: [Workout.ID]

    /// What it says under the workout's name: "Up today", "Up next, since Tuesday", or, from a
    /// week back, "Up next, since Nov 17"; not up, "Up Thursday". Nil with no days chosen.
    public func line(now: Date, calendar: Calendar, locale: Locale = .current) -> String? {
        guard let upFrom else { return nil }
        guard isUp else {
            return "Up \(Self.day(upFrom, calendar: calendar, locale: locale, wide: true))"
        }
        let today = calendar.startOfDay(for: now)
        if upFrom == today {
            return "Up today"
        }
        let days = calendar.dateComponents([.day], from: upFrom, to: today).day ?? 0
        let since = Self.day(upFrom, calendar: calendar, locale: locale, wide: days < 7)
        return "Up next, since \(since)"
    }

    /// "Tuesday", or with `wide` false, "Nov 17".
    private static func day(_ day: Date, calendar: Calendar, locale: Locale, wide: Bool) -> String {
        var style = wide
            ? Date.FormatStyle.dateTime.weekday(.wide)
            : Date.FormatStyle.dateTime.month(.abbreviated).day()
        style.locale = locale
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return day.formatted(style)
    }
}
