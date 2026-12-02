import Foundation

/// The week planned on Routine: the days you train, the workouts, and how their order comes
/// around, Loop or Shuffle (`Ordering`). On each day you train, the next workout is up, and a
/// missed one stays up until it is done (`upNext(finishes:now:calendar:)`). Only these, the day
/// it started, and Shuffle's draw are stored; what comes next is worked out each time from them
/// and the finished workouts, through one function (`coming(after:count:)`).
public struct WeekPlan: Equatable, Sendable {
    /// How the workouts' order comes around.
    public enum Ordering: String, Sendable, CaseIterable {
        /// In the order listed, around again.
        case loop
        /// Each next drawn at random, weighted toward the one waited on longest (`Shuffle`).
        case shuffle
    }

    /// Calendar weekday numbers, 1 (Sunday) to 7 (Saturday), whatever the week's first day.
    public var trainingDays: Set<Int> {
        didSet { endIfEmpty() }
    }

    /// Saved workouts' ids, each at most once, in the order listed.
    public private(set) var order: [Workout.ID] {
        didSet { endIfEmpty() }
    }

    /// When the plan started: first had a day to train and a workout in its order
    /// (`markStart(at:)`). Nothing is up before the first day you train from that day on, so a
    /// plan never trained counts its misses from its start. Nil while it lacks either.
    public private(set) var startedAt: Date?

    /// Loop until Shuffle is chosen (`choose(_:finishes:)`).
    public internal(set) var ordering: Ordering

    /// What Shuffle draws from, before it is ever chosen too, so the schedule choosing it
    /// gives is the same launch after launch. A plan gets one as the store first reads it, or
    /// as one is made where none was stored (`Store.weekPlan()`), and keeps it.
    public private(set) var seed: UInt64?

    /// Shuffle's draw, from the first time Shuffle was chosen on: while Shuffle is chosen, what
    /// comes next; while Loop is, what is up until a workout is finished (`Shuffle`). Nil before.
    public internal(set) var shuffle: Shuffle?

    public init(
        trainingDays: Set<Int> = [],
        order: [Workout.ID] = [],
        startedAt: Date? = nil,
        ordering: Ordering = .loop,
        seed: UInt64? = nil,
        shuffle: Shuffle? = nil,
    ) {
        self.trainingDays = trainingDays.filter { (1 ... 7).contains($0) }
        self.order = []
        for id in order where !self.order.contains(id) {
            self.order.append(id)
        }
        let isSet = !self.trainingDays.isEmpty && !self.order.isEmpty
        self.startedAt = isSet ? startedAt : nil
        self.ordering = ordering
        self.seed = seed ?? shuffle?.seed
        self.shuffle = shuffle
    }

    /// Gives the plan Shuffle's seed, unless it has one.
    public mutating func giveSeed(_ seed: @autoclosure () -> UInt64) {
        if self.seed == nil {
            self.seed = seed()
        }
    }

    /// Starts the plan at the start of `now`'s day if it has a day and a workout and had not
    /// started: a workout done earlier that day counts, so one done today is never up again
    /// today because the plan started after it.
    public mutating func markStart(at now: Date, calendar: Calendar) {
        if startedAt == nil, !trainingDays.isEmpty, !order.isEmpty {
            startedAt = calendar.startOfDay(for: now)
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
        Self(
            trainingDays: trainingDays,
            order: order.filter(kept.contains),
            startedAt: startedAt,
            ordering: ordering,
            seed: seed,
            shuffle: shuffle,
        )
    }

    /// The workout next, whether it is up today, and since which day; nil with no workout in
    /// the order.
    ///
    /// The next is the first of `coming(after:count:)`: in Loop, the one after the latest
    /// finished workout that is in the order now, wrapping from last to first, whichever day it
    /// was done and whether or not it was the one up, and with none done, the first, except
    /// that Loop chosen from Shuffle keeps Shuffle's next until a workout is finished; in
    /// Shuffle, its next pick. It is up from the first day you train after the
    /// day the latest finished, and stays up every day after, a day you train or not, until a
    /// workout in the order is finished. A plan starts at its first workout: finishes from
    /// before it started count for nothing, and with none since, the first is up from the
    /// first day you train on or after the day it started, so a plan made on a Monday you train
    /// and never done reads "Up next, since Monday" on Wednesday. With no days chosen nothing is
    /// ever up.
    public func upNext(finishes: [WorkoutFinish], now: Date, calendar: Calendar) -> UpNext? {
        let counted = counted(finishes)
        guard let next = coming(after: counted, count: 1).first else { return nil }
        let last = counted.last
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
        return UpNext(workoutID: next, upFrom: upFrom, isUp: upFrom.map { $0 <= today } ?? false)
    }

    /// The next `count` workouts and the day the plan puts each on, as Routine's schedule
    /// shows them (`schedule(finishes:now:calendar:count:)`); none with no days chosen or no
    /// workout in the order.
    ///
    /// The first is the one up (`upNext(finishes:now:calendar:)`), on the day it is up from,
    /// or today once that day has come: a missed one that slid is up today, a day you train or
    /// not, as its row reads "Up next". Each day you train after it takes the next
    /// (`coming(after:count:)`), as if each were done on its day.
    public func queue(
        finishes: [WorkoutFinish],
        now: Date,
        calendar: Calendar,
        count: Int = 4,
    ) -> [Queued] {
        guard let up = upNext(finishes: finishes, now: now, calendar: calendar),
              let upFrom = up.upFrom
        else { return [] }
        var day = max(upFrom, calendar.startOfDay(for: now))
        var queued: [Queued] = []
        for workoutID in coming(after: counted(finishes), count: count) {
            queued.append(Queued(day: day, workoutID: workoutID))
            guard let next = firstTrainingDay(after: day, calendar: calendar) else { break }
            day = next
        }
        return queued
    }

    /// How far Routine's schedule reaches, in days from today: four weeks.
    public static let scheduleReach = 28

    /// The first `count` days of Routine's schedule, its wheel's rows:
    /// `queue(finishes:now:calendar:count:)` before `scheduleReach` days from today, so it
    /// starts today or later, a missed one up being today's, and ends within four weeks. A longer
    /// count starts with the shorter one's days, Shuffle's later picks drawn from the stored
    /// seed, so a day reads the same however many are asked for.
    public func schedule(
        finishes: [WorkoutFinish],
        now: Date,
        calendar: Calendar,
        count: Int,
    ) -> [Queued] {
        let today = calendar.startOfDay(for: now)
        guard let end = calendar.date(byAdding: .day, value: Self.scheduleReach, to: today)
        else { return [] }
        return queue(finishes: finishes, now: now, calendar: calendar, count: count)
            .filter { $0.day < end }
    }

    /// The plan as it would be with `ordering` chosen now (`choose(_:finishes:)`), this one
    /// unchanged, the draw choosing it keeps.
    public func choosing(_ ordering: Ordering, finishes: [WorkoutFinish]) -> Self {
        var chosen = self
        chosen.choose(ordering, finishes: finishes)
        return chosen
    }

    /// A day and the workout the plan puts on it (`queue(finishes:now:calendar:count:)`).
    public struct Queued: Equatable, Sendable {
        /// The start of the day.
        public let day: Date
        public let workoutID: Workout.ID

        public init(day: Date, workoutID: Workout.ID) {
            self.day = day
            self.workoutID = workoutID
        }
    }

    /// The finishes the plan counts, oldest first: of workouts in the order now, since it
    /// started.
    func counted(_ finishes: [WorkoutFinish]) -> [WorkoutFinish] {
        finishes
            .filter { order.contains($0.workoutID) && $0.endedAt >= startedAt ?? .distantPast }
            .sorted { $0.endedAt < $1.endedAt }
    }

    /// The next `count` workouts, in the order they come after the `counted` finishes, as Loop
    /// or Shuffle orders them: what is up, what launch opens, and Routine's schedule all
    /// read this. Empty with no workout in the order.
    func coming(after counted: [WorkoutFinish], count: Int) -> [Workout.ID] {
        guard !order.isEmpty else { return [] }
        if ordering == .shuffle, let shuffle {
            return shuffle.coming(in: order, after: counted, count: count)
        }
        // The one after the last done; to have only the one up move the order on, this is
        // where it would change. Just back from Shuffle, the one Shuffle had up.
        let start = loopsFirst(after: counted).flatMap { order.firstIndex(of: $0) }
            ?? counted.last
            .flatMap { order.firstIndex(of: $0.workoutID) }
            .map { order.index(after: $0) % order.count } ?? 0
        return (0 ..< count).map { order[(start + $0) % order.count] }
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

    /// What a workout's row says of a day it comes up on, from today: "Up today", "Up
    /// Thursday" within the week, past it "Up Dec 15".
    public static func coming(
        on day: Date,
        now: Date,
        calendar: Calendar,
        locale: Locale = .current,
    ) -> String {
        let today = calendar.startOfDay(for: now)
        let start = calendar.startOfDay(for: day)
        if start == today {
            return "Up today"
        }
        let days = calendar.dateComponents([.day], from: today, to: start).day ?? 0
        return "Up \(Self.day(start, calendar: calendar, locale: locale, wide: days < 7))"
    }

    /// "Tuesday", or with `wide` false, "Nov 17".
    static func day(_ day: Date, calendar: Calendar, locale: Locale, wide: Bool) -> String {
        var style = wide
            ? Date.FormatStyle.dateTime.weekday(.wide)
            : Date.FormatStyle.dateTime.month(.abbreviated).day()
        style.locale = locale
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return day.formatted(style)
    }
}
