import Foundation

/// Everything a person has scheduled: one or more subroutines, each with its own days, times,
/// and workouts, none ever moving another. What it adds to them is which comes first: the
/// soonest, and at one time, the one made first, whose card is higher on Routine. With one
/// subroutine, every answer is that one's.
public struct Routine: Equatable, Sendable {
    /// In the order they were made; never empty.
    public private(set) var subroutines: [Subroutine]

    /// A routine of `subroutines`, or with none, of one empty, named "Main".
    public init(_ subroutines: [Subroutine] = []) {
        self.subroutines = subroutines.isEmpty ? [Subroutine(name: Self.mainName)] : subroutines
    }

    /// The one made first.
    public var first: Subroutine {
        subroutines[0]
    }

    public subscript(id: Subroutine.ID) -> Subroutine? {
        subroutines.first { $0.id == id }
    }

    /// Makes `change` to the subroutine `id` alone; nothing with no such one.
    public mutating func edit(_ id: Subroutine.ID, _ change: (inout Subroutine) -> Void) {
        guard let index = subroutines.firstIndex(where: { $0.id == id }) else { return }
        change(&subroutines[index])
    }

    /// Makes `change` to each subroutine.
    public mutating func editEach(_ change: (inout Subroutine) -> Void) {
        for index in subroutines.indices {
            change(&subroutines[index])
        }
    }

    /// Adds a subroutine with no days and no workouts, last made, at the first of 7:00 AM, 6:00 PM,
    /// and noon that no other is at, named "New subroutine", with `seed` for Shuffle.
    public mutating func add(seed: UInt64) -> Subroutine.ID {
        keepNames()
        let taken = Set(subroutines.flatMap(\.usedTimes))
        let time = [7, 18].map { $0 * 60 }.first { !taken.contains($0) } ?? 12 * 60
        let new = Subroutine(
            name: Self.newName,
            seed: seed,
            times: WorkoutTimes(usual: time),
        )
        subroutines.append(new)
        return new.id
    }

    /// Deletes the subroutine `id`, its workouts staying saved; the only one stays.
    public mutating func delete(_ id: Subroutine.ID) {
        guard subroutines.count > 1 else { return }
        keepNames()
        subroutines.removeAll { $0.id == id }
    }

    /// The routine with only the workouts in `kept` in its orders: a workout deleted drops out.
    public func keeping(_ kept: Set<Workout.ID>) -> Self {
        Self(subroutines.map { $0.keeping(kept) })
    }

    /// Whether it schedules anything: a subroutine does (`Subroutine.isSet`).
    public var isSet: Bool {
        subroutines.contains(where: \.isSet)
    }

    /// The workout next: of each subroutine's (`Subroutine.upNext(finishes:now:calendar:)`), the
    /// one that starts soonest, a missed one being today's. One done today drops out by itself:
    /// its subroutine's next is a later day's. Nil with nothing scheduled.
    public func next(finishes: [WorkoutFinish], now: Date, calendar: Calendar) -> UpNext? {
        let today = calendar.startOfDay(for: now)
        let coming = subroutines.compactMap { subroutine -> (upNext: UpNext, startsAt: Date)? in
            let up = subroutine.upNext(finishes: finishes, now: now, calendar: calendar)
            guard let up, let upFrom = up.upFrom else { return nil }
            let day = max(upFrom, today)
            return (up, subroutine.start(on: day, calendar: calendar))
        }
        return coming.min { $0.startsAt < $1.startsAt }?.upNext
    }

    /// The workouts coming in the `days` days from `now`'s, each subroutine's
    /// (`Subroutine.upcoming(finishes:now:calendar:days:called:minutes:name:)`), by when they
    /// start.
    public func upcoming(
        finishes: [WorkoutFinish],
        now: Date,
        calendar: Calendar,
        days: Int = 14,
        minutes: (Workout.ID) -> Int,
        name: (Workout.ID) -> String,
    ) -> [UpcomingWorkout] {
        let coming = subroutines.flatMap { subroutine in
            subroutine.upcoming(
                finishes: finishes,
                now: now,
                calendar: calendar,
                days: days,
                called: subroutines.count > 1 ? self.name(of: subroutine.id) : nil,
                minutes: minutes,
                name: name,
            )
        }
        return coming.sorted { $0.startsAt < $1.startsAt }
    }

    /// The subroutine a workout started at `now` counts for, chosen once, at Start
    /// (`WorkoutSession.subroutineID`), as a workout may be in several: the one whose turn its
    /// day and time say (`Outlook.turn(of:startedFrom:)`). Nil with none.
    public func subroutine(
        counting workout: Workout.ID,
        startedFrom started: Subroutine.ID? = nil,
        finishes: [WorkoutFinish],
        now: Date,
        calendar: Calendar,
    ) -> Subroutine.ID? {
        let parts = subroutines.map {
            Outlook.Part($0, $0.outlook(finishes: finishes, now: now, calendar: calendar))
        }
        return Outlook(parts, calendar: calendar)
            .turn(of: workout, startedFrom: started)?.subroutine.id
    }
}
