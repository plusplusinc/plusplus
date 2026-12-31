import Foundation

/// One part of the routine (`Routine`), planned on Routine: the days you train, the workouts, and
/// how their order comes around, Loop or Shuffle (`Ordering`). On each day you train, the next
/// workout is up, and a missed one stays up until it is done (`upNext(finishes:now:calendar:)`).
/// Only these, its name, the workouts' times, and Shuffle's draw are stored; what comes next is
/// worked out each time from them and the finished workouts, through one function
/// (`coming(after:count:)`).
public struct Subroutine: Identifiable, Equatable, Sendable {
    /// How the workouts' order comes around.
    public enum Ordering: String, Sendable {
        /// In the order listed, around again.
        case loop
        /// Dealt in a random order, each once a pass, then dealt again (`Shuffle`).
        case shuffle
    }

    public let id: UUID

    /// Its name; empty for one from before each was given one as it was made
    /// (`Routine.name(of:)`).
    public var name: String

    /// Calendar weekday numbers, 1 (Sunday) to 7 (Saturday), whatever the week's first day.
    public var trainingDays: Set<Int>

    /// Saved workouts' ids, each at most once, in the order listed.
    public private(set) var order: [Workout.ID]

    /// The ordering chosen: Loop until Shuffle is (`choose(_:finishes:now:calendar:)`). What comes
    /// next goes by the one in effect (`inEffect`).
    public internal(set) var ordering: Ordering

    /// The fewest workouts Shuffle is for: two only take turns.
    public static let fewestShuffled = 3

    /// The ordering the workouts come around in now: the one chosen, but Loop while there are
    /// fewer than `fewestShuffled`, the choice kept for when there are enough again.
    public var inEffect: Ordering {
        order.count < Self.fewestShuffled ? .loop : ordering
    }

    /// What Shuffle draws from, before it is ever chosen too, so the schedule choosing it
    /// gives is the same launch after launch. A plan gets one as the store first reads it, or
    /// as one is made where none was stored (`Store.routine()`), and keeps it.
    public private(set) var seed: UInt64?

    /// Shuffle's draw, from the first time Shuffle was chosen or the order changed on Routine:
    /// while Shuffle is in effect, what comes next; while Loop is, its start holds the first listed
    /// next until a workout is finished (`heldFirst(after:)`). Nil before.
    public internal(set) var shuffle: Shuffle?

    /// When in the day the workouts start.
    public var times: WorkoutTimes

    public init(
        id: UUID = UUID(),
        name: String = "",
        trainingDays: Set<Int> = [],
        order: [Workout.ID] = [],
        ordering: Ordering = .loop,
        seed: UInt64? = nil,
        shuffle: Shuffle? = nil,
        times: WorkoutTimes = WorkoutTimes(),
    ) {
        self.id = id
        self.name = name
        self.trainingDays = trainingDays.filter { (1 ... 7).contains($0) }
        self.order = []
        for id in order where !self.order.contains(id) {
            self.order.append(id)
        }
        self.ordering = ordering
        self.seed = seed ?? shuffle?.seed
        self.shuffle = shuffle
        self.times = times
    }

    /// Gives the plan Shuffle's seed, unless it has one.
    public mutating func giveSeed(_ seed: @autoclosure () -> UInt64) {
        if self.seed == nil {
            self.seed = seed()
        }
    }

    /// Puts the order in the order of `ids`, the ones in it; any of it left out keeps its turn
    /// after them. Nothing else changes: Routine's reorder is `reorder(_:finishes:now:)`.
    public mutating func reorder(_ ids: [Workout.ID]) {
        let kept = ids.filter(order.contains)
        order = kept + order.filter { !kept.contains($0) }
    }

    /// Adds `id` at the end of the order, unless it is in it already. Nothing else changes:
    /// Routine's add is `add(_:finishes:now:)`.
    public mutating func add(_ id: Workout.ID) {
        if !order.contains(id) {
            order.append(id)
        }
    }

    /// Takes `id` out of the order, the rest closing up, as a workout deleted leaves it
    /// (`keeping(_:)`): Routine's remove is `remove(_:finishes:now:)`.
    public mutating func remove(_ id: Workout.ID) {
        self = keeping(Set(order).subtracting([id]))
    }

    /// The plan with only the workouts in `kept` in its order: a workout deleted drops out. Where
    /// that leaves too few for the Shuffle chosen, the draw's start goes, or it would hold the
    /// first listed next (`heldFirst(after:)`), even the one just done: the one after the last
    /// finished is next.
    public func keeping(_ kept: Set<Workout.ID>) -> Self {
        var plan = self
        plan.order = order.filter(kept.contains)
        if plan.inEffect != inEffect, let seed {
            plan.shuffle = holdDraw(from: nil, seed: seed)
        }
        return plan
    }

    /// Whether it schedules anything: a day is chosen and a workout is in the order.
    public var isSet: Bool {
        !trainingDays.isEmpty && !order.isEmpty
    }

    /// The workout next, whether it is up today, and since which day; nil with no workout in
    /// the order.
    ///
    /// The next is the first of `coming(after:count:)`: in Loop, the one after the latest
    /// finished workout that is in the order now, wrapping from last to first, whichever day it
    /// was done and whether or not it was the one up, and with none done, the first, except
    /// that after a change to the order on Routine the first listed is next until a workout is
    /// finished (`reorder(_:finishes:now:)`); in
    /// Shuffle, its next pick. Every finish of a workout in the order counts, whenever it was,
    /// but one stored for another subroutine.
    /// It is up from the first day you train after the day the latest finished began, and stays up
    /// every day you train after, until a workout in the order is finished; with none finished,
    /// from the first day you train, today or later, so a plan never done is never behind. On a
    /// day you don't train nothing is up: a missed one comes up again the next day you train,
    /// and `upFrom` is that day. With no days chosen nothing is ever up.
    public func upNext(finishes: [WorkoutFinish], now: Date, calendar: Calendar) -> UpNext? {
        let counted = counted(finishes)
        return upNext(
            counted: counted,
            next: coming(after: counted, count: 1).first,
            now: now,
            calendar: calendar,
        )
    }

    /// `upNext(finishes:now:calendar:)` from the `counted` finishes and the workout `next`
    /// after them.
    func upNext(
        counted: [WorkoutFinish],
        next: Workout.ID?,
        now: Date,
        calendar: Calendar,
    ) -> UpNext? {
        guard let next else { return nil }
        let today = calendar.startOfDay(for: now)
        let due = counted.last.map {
            firstTrainingDay(after: calendar.startOfDay(for: $0.startedAt), calendar: calendar)
        } ?? today
        let upFrom: Date? = if let due, due > today || isTrainingDay(today, calendar: calendar) {
            due
        } else {
            firstTrainingDay(after: today, calendar: calendar)
        }
        return UpNext(workoutID: next, upFrom: upFrom, isUp: upFrom.map { $0 <= today } ?? false)
    }

    /// The next `count` workouts and the day the plan puts each on, as the rows' day lines read
    /// them (`outlook(finishes:now:calendar:)`); none with no days chosen or no workout in the
    /// order. It starts today or later, a missed one up being today's, and a longer count
    /// starts with the shorter one's days, Shuffle's later picks drawn from the stored seed, so
    /// a day reads the same however many are asked for.
    ///
    /// The first is the one up (`upNext(finishes:now:calendar:)`), on the day it is up from,
    /// or today once that day has come: a missed one that slid is up today, as its row reads
    /// "Today", and on a day you don't train reads the next you do. Each day you train after it
    /// takes the next
    /// (`coming(after:count:)`), as if each were done on its day.
    public func queue(
        finishes: [WorkoutFinish],
        now: Date,
        calendar: Calendar,
        count: Int = 4,
    ) -> [Queued] {
        let counted = counted(finishes)
        let coming = coming(after: counted, count: count)
        return queue(
            up: upNext(counted: counted, next: coming.first, now: now, calendar: calendar),
            coming: coming,
            now: now,
            calendar: calendar,
        )
    }

    /// `queue(finishes:now:calendar:count:)` for the workouts `coming`, the first `up`.
    func queue(
        up: UpNext?,
        coming: [Workout.ID],
        now: Date,
        calendar: Calendar,
    ) -> [Queued] {
        guard let upFrom = up?.upFrom else { return [] }
        var day = max(upFrom, calendar.startOfDay(for: now))
        var queued: [Queued] = []
        for workoutID in coming {
            queued.append(Queued(day: day, workoutID: workoutID))
            guard let next = firstTrainingDay(after: day, calendar: calendar) else { break }
            day = next
        }
        return queued
    }

    /// How many of the workouts coming the schedule reads, so each in the order comes up in it
    /// at least once, however few days you train: with Loop, the order's count does; with
    /// Shuffle, the rest of the pass and the next pass, which deals every one, at most twice it.
    var scheduleReach: Int {
        order.count * 2
    }

    /// The plan as it would be with `ordering` chosen at `now`
    /// (`choose(_:finishes:now:calendar:)`), this one unchanged, the draw choosing it keeps.
    public func choosing(
        _ ordering: Ordering,
        finishes: [WorkoutFinish],
        now: Date,
        calendar: Calendar = .current,
    ) -> Self {
        var chosen = self
        chosen.choose(ordering, finishes: finishes, now: now, calendar: calendar)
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

    /// The workouts as Routine lists them, top to bottom.
    ///
    /// With Loop, the order from the workout next, around: the one done last is at the bottom,
    /// unless the order was changed since (`reorder(_:finishes:now:)`). With Shuffle, each by when
    /// it next comes up, as its first `scheduleReach` picks draw them, and last, any finished on
    /// `now`'s day other than the first, in the
    /// order they finished.
    public func rows(finishes: [WorkoutFinish], now: Date, calendar: Calendar) -> [Workout.ID] {
        rows(counted: counted(finishes), now: now, calendar: calendar)
    }

    /// `rows(finishes:now:calendar:)` from the `counted` finishes.
    func rows(counted: [WorkoutFinish], now: Date, calendar: Calendar) -> [Workout.ID] {
        let isShuffled = inEffect == .shuffle && shuffle != nil
        return rows(
            counted: counted,
            coming: coming(after: counted, count: isShuffled ? scheduleReach : 1),
            now: now,
            calendar: calendar,
        )
    }

    /// `rows(finishes:now:calendar:)` from the `counted` finishes and the workouts `coming`
    /// after them, `scheduleReach` of them with Shuffle.
    func rows(
        counted: [WorkoutFinish],
        coming: [Workout.ID],
        now: Date,
        calendar: Calendar,
    ) -> [Workout.ID] {
        guard inEffect == .shuffle, shuffle != nil else { return loopRows(next: coming.first) }
        var rows: [Workout.ID] = []
        for id in coming where !rows.contains(id) {
            rows.append(id)
        }
        let sunk = Self.finished(on: now, finishes: counted, calendar: calendar)
            .filter { $0 != rows.first }
        return rows.filter { !sunk.contains($0) } + sunk
    }

    /// The workouts finished on `day`'s day, each once, in the order they last finished; one
    /// that ran past midnight is the day it began's.
    public static func finished(
        on day: Date,
        finishes: [WorkoutFinish],
        calendar: Calendar,
    ) -> [Workout.ID] {
        // The day's bounds once, not a calendar check per finish: the log can be long. A day
        // whose midnight the clocks skip ends at the next midnight, not 24 hours after it starts.
        guard let bounds = calendar.dateInterval(of: .day, for: day) else { return [] }
        let today = finishes
            .filter { $0.startedAt >= bounds.start && $0.startedAt < bounds.end }
            .sorted { $0.endedAt < $1.endedAt }
            .map(\.workoutID)
        return today.enumerated()
            .filter { !today[($0.offset + 1)...].contains($0.element) }
            .map(\.element)
    }

    /// Loop's rows: the order from the workout `next`, around.
    func loopRows(next: Workout.ID?) -> [Workout.ID] {
        guard let next, let start = order.firstIndex(of: next) else { return order }
        return Array(order[start...] + order[..<start])
    }

    /// The finishes the plan counts, oldest first: of workouts in the order now, and its own.
    func counted(_ finishes: [WorkoutFinish]) -> [WorkoutFinish] {
        let inOrder = Set(order)
        return own(finishes)
            .filter { inOrder.contains($0.workoutID) }
            .sorted { $0.endedAt < $1.endedAt }
    }

    /// The finishes that aren't another subroutine's: stored for this one, or for none. One
    /// stored for a subroutine since deleted is no other's.
    func own(_ finishes: [WorkoutFinish]) -> [WorkoutFinish] {
        finishes.filter { $0.subroutineID == nil || $0.subroutineID == id }
    }

    /// The next `count` workouts, in the order they come after the `counted` finishes, as Loop
    /// or Shuffle orders them: what is up, what launch opens, and the schedule all
    /// read this. Empty with no workout in the order.
    func coming(after counted: [WorkoutFinish], count: Int) -> [Workout.ID] {
        guard !order.isEmpty else { return [] }
        if inEffect == .shuffle, let shuffle {
            return shuffle.coming(in: order, after: counted, count: count)
        }
        // The one after the last done; to have only the one up move the order on, this is
        // where it would change. Just after a change on Routine, the top row.
        let start = heldFirst(after: counted).flatMap { order.firstIndex(of: $0) }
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

/// A finished time through a workout, as the routine reads it: which workout, when it began,
/// and when it ended. Finish workout makes one; Discard does not.
public struct WorkoutFinish: Equatable, Sendable {
    public let workoutID: Workout.ID
    /// What day it counts for, as Log lists it: one ending after midnight is the day it began's.
    public let startedAt: Date
    /// What order it comes in among the others.
    public let endedAt: Date
    /// The subroutine it counts for (`WorkoutSession.subroutineID`); nil counts for each that
    /// has its workout.
    public let subroutineID: Subroutine.ID?

    public init(
        workoutID: Workout.ID,
        startedAt: Date,
        endedAt: Date,
        subroutineID: Subroutine.ID? = nil,
    ) {
        self.workoutID = workoutID
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.subroutineID = subroutineID
    }
}

extension WorkoutLog {
    /// Each finished workout, as the routine reads it.
    public var finishes: [WorkoutFinish] {
        workoutSessions.compactMap { workoutSession in
            workoutSession.endedAt.map {
                WorkoutFinish(
                    workoutID: workoutSession.workoutID,
                    startedAt: workoutSession.startedAt,
                    endedAt: $0,
                    subroutineID: workoutSession.subroutineID,
                )
            }
        }
    }
}
