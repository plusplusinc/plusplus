import Foundation

/// The week planned on Week: the days you train, and the workouts in the order they come up.
/// On each day you train, the next workout in the order is up, and a missed one stays up until
/// it is done (`upNext(finishes:now:calendar:)`). Only these two and the day it started are
/// stored; what is up is worked out each time from them and the finished workouts.
public struct WeekPlan: Equatable, Sendable {
    /// Calendar weekday numbers, 1 (Sunday) to 7 (Saturday), whatever the week's first day.
    public var trainingDays: Set<Int> {
        didSet { endIfEmpty() }
    }

    /// Saved workouts' ids, each at most once, in the order they come up.
    public private(set) var order: [Workout.ID] {
        didSet { endIfEmpty() }
    }

    /// When the plan started: first had a day to train and a workout in its order
    /// (`markStart(at:)`). Nothing is up before the first day you train from that day on, so a
    /// plan never trained counts its misses from its start. Nil while it lacks either.
    public private(set) var startedAt: Date?

    public init(trainingDays: Set<Int> = [], order: [Workout.ID] = [], startedAt: Date? = nil) {
        self.trainingDays = trainingDays.filter { (1 ... 7).contains($0) }
        self.order = []
        for id in order where !self.order.contains(id) {
            self.order.append(id)
        }
        let isSet = !self.trainingDays.isEmpty && !self.order.isEmpty
        self.startedAt = isSet ? startedAt : nil
    }

    /// Starts the plan at `now` if it has a day and a workout and had not started.
    public mutating func markStart(at now: Date) {
        if startedAt == nil, !trainingDays.isEmpty, !order.isEmpty {
            startedAt = now
        }
    }

    /// A plan emptied of its days or its workouts starts again when it is set up again.
    private mutating func endIfEmpty() {
        if trainingDays.isEmpty || order.isEmpty {
            startedAt = nil
        }
    }

    /// Puts the order in the order of `ids`, the ones in it; any of it left out keeps its turn
    /// after them.
    public mutating func reorder(_ ids: [Workout.ID]) {
        let kept = ids.filter(order.contains)
        order = kept + order.filter { !kept.contains($0) }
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

    /// The plan with only the workouts in `kept` in its order: a workout deleted drops out.
    public func keeping(_ kept: Set<Workout.ID>) -> Self {
        Self(trainingDays: trainingDays, order: order.filter(kept.contains), startedAt: startedAt)
    }

    /// The workout next in the order, whether it is up today, and since which day; nil with no
    /// workout in the order.
    ///
    /// The next is the one after the latest finished workout that is in the order now, wrapping
    /// from last to first, whichever day it was done and whether or not it was the one up; with
    /// none done, the first. It is up from the first day you train after the day that one
    /// finished, and stays up every day after, a day you train or not, until a workout in the
    /// order is finished. A plan starts at its first workout: finishes from before it started
    /// count for nothing, and with none since, the first is up from the first day you train on
    /// or after the day it started, so a plan made on a Monday you train and never done reads
    /// "Up next, since Monday" on Wednesday. With no days chosen nothing is ever up.
    public func upNext(finishes: [WorkoutFinish], now: Date, calendar: Calendar) -> UpNext? {
        guard let first = order.first else { return nil }
        let last = finishes
            .filter { order.contains($0.workoutID) && $0.endedAt >= startedAt ?? .distantPast }
            .max { $0.endedAt < $1.endedAt }
        // The one after the last done; to have only the one up move the order on, this is
        // where it would change.
        let next = last
            .flatMap { order.firstIndex(of: $0.workoutID) }
            .map { order[(order.index(after: $0)) % order.count] } ?? first
        let today = calendar.startOfDay(for: now)
        // With no start stored, nothing done starts it today.
        let fromStart = (startedAt ?? (last == nil ? now : nil)).flatMap { started in
            let start = calendar.startOfDay(for: started)
            return isTrainingDay(start, calendar: calendar)
                ? start
                : firstTrainingDay(after: start, calendar: calendar)
        }
        let afterLast = last.flatMap {
            firstTrainingDay(after: calendar.startOfDay(for: $0.endedAt), calendar: calendar)
        }
        let upFrom = [fromStart, afterLast].compactMap(\.self).max()
        let place = order.firstIndex(of: next) ?? 0
        return UpNext(
            workoutID: next,
            upFrom: upFrom,
            isUp: upFrom.map { $0 <= today } ?? false,
            queue: Array(order[place...] + order[..<place]),
        )
    }

    /// The workouts the plan puts on each coming day, from today through the 13 days after it,
    /// as Routine's Coming up lists them; none with no days chosen or no workout in the order.
    ///
    /// The first is the one up (`upNext(finishes:now:calendar:)`), on the day it is up from,
    /// or today once that day has come: a missed one that slid is up today, a day you train or
    /// not, as its row reads "Up next". Each day you train after it takes the next in the
    /// order, coming around to the first after the last, as if each were done on its day.
    public func comingUp(
        finishes: [WorkoutFinish],
        now: Date,
        calendar: Calendar,
        days: Int = 14,
    ) -> [Coming] {
        guard let up = upNext(finishes: finishes, now: now, calendar: calendar),
              let upFrom = up.upFrom
        else { return [] }
        let today = calendar.startOfDay(for: now)
        guard let end = calendar.date(byAdding: .day, value: days, to: today) else { return [] }
        var day = max(upFrom, today)
        var coming: [Coming] = []
        while day < end {
            coming.append(Coming(day: day, workoutID: up.queue[coming.count % up.queue.count]))
            guard let next = firstTrainingDay(after: day, calendar: calendar) else { break }
            day = next
        }
        return coming
    }

    /// A day and the workout the plan puts on it (`comingUp(finishes:now:calendar:days:)`).
    public struct Coming: Equatable, Sendable {
        /// The start of the day.
        public let day: Date
        public let workoutID: Workout.ID

        public init(day: Date, workoutID: Workout.ID) {
            self.day = day
            self.workoutID = workoutID
        }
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
    /// `short`, as a Routine row leads its line with it, an up one since an earlier day reads
    /// "Up next" alone.
    public func line(
        now: Date,
        calendar: Calendar,
        locale: Locale = .current,
        short: Bool = false,
    ) -> String? {
        guard let upFrom else { return nil }
        guard isUp else {
            return "Up \(Self.day(upFrom, calendar: calendar, locale: locale, wide: true))"
        }
        let today = calendar.startOfDay(for: now)
        if upFrom == today {
            return "Up today"
        }
        if short {
            return "Up next"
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
