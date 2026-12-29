import Foundation

/// A row of a finished workout's list: an exercise, and what was done of it.
public struct FinishedItem: Identifiable, Equatable, Sendable {
    /// The row it was done in, and the exercise, as a row can have changed to another midway.
    public struct Key: Hashable, Sendable {
        public let row: WorkoutExercise.ID
        public let exercise: Exercise.ID
    }

    public let id: Key
    public let name: String
    /// What was done, or nil for an exercise with no set done.
    public let logged: LoggedExercise?
    /// How many sets the plan asked for, where fewer were done; else nil.
    public let setsPlanned: Int?
    /// Whether it is in a superset with the one after it.
    public internal(set) var joinsNext: Bool

    /// How it went against its plan: over or under it, fewer sets than it asked for included; nil
    /// as planned.
    public var standing: AgainstPlan? {
        logged?.planNote()?.against ?? (setsPlanned == nil ? nil : .less)
    }

    fileprivate func did(_ span: HeartRateSpan) -> Bool {
        span.exercise == id.exercise && logged?.rounds.contains { round in
            round.sides.contains { $0.planned.wholeSet == span.set }
        } == true
    }
}

extension FinishedWorkout {
    /// The workout's rows in its order, each with what was done in it, then any exercise done in a
    /// row since taken out or changed to another.
    public func items(in list: ExerciseList) -> [FinishedItem] {
        let joined = workout.joinedToNext
        let rows = workout.exercises.map { row in
            let logged = logged(in: list) { $0.row == row.id && $0.exerciseID == row.exercise.id }
                .first
            return FinishedItem(
                id: .init(row: row.id, exercise: row.exercise.id),
                name: row.exercise.name,
                logged: logged,
                setsPlanned: logged.flatMap { $0.rounds.count < row.plan.sets ? row.plan.sets : nil
                },
                joinsNext: joined.contains(row.id),
            )
        }
        let ids = Set(rows.map(\.id))
        return rows +
            logged(in: list) { !ids.contains(.init(row: $0.row, exercise: $0.exerciseID)) }
            .map(FinishedItem.init)
    }

    private func logged(
        in list: ExerciseList,
        where isIncluded: (LoggedSet) -> Bool,
    ) -> [LoggedExercise] {
        var part = workoutSession
        part.sets = part.sets.filter(isIncluded)
        return part.loggedExercises(in: list)
    }
}

extension WorkoutSession {
    /// Each exercise done once, in the order first done, as Log lists them, those of a superset of
    /// `workout`, as it is now, together.
    public func items(in list: ExerciseList, of workout: Workout?) -> [FinishedItem] {
        let logged = loggedExercises(in: list)
        let groups = workout?.supersets(in: logged) ?? logged.map { [$0] }
        return groups.flatMap { group in
            group.enumerated().map { index, exercise in
                var item = FinishedItem(exercise)
                item.joinsNext = index + 1 < group.count
                return item
            }
        }
    }
}

extension FinishedItem {
    fileprivate init(_ logged: LoggedExercise) {
        self.init(
            id: .init(row: logged.rounds[0].sides[0].row, exercise: logged.id),
            name: logged.name,
            logged: logged,
            setsPlanned: nil,
            joinsNext: false,
        )
    }
}

/// The highest and lowest heart rate of an exercise, each when it was read.
public struct HeartRateExtremes: Equatable, Sendable {
    public let high: HeartRate
    public let low: HeartRate

    /// "High 151, low 104 beats per minute", for VoiceOver.
    public func spoken(locale: Locale = .current) -> String {
        let (high, low) = (high.beats.localized(locale), low.beats.localized(locale))
        return "High \(high), low \(low) beats per minute"
    }
}

/// An exercise's own heart rate, over the time it took: from its start, 0, to its end, 1.
public struct ExerciseHeartRate: Equatable, Sendable {
    public let line: HeartRateLine
    /// From when to when each of its sets was done.
    public let sets: [ClosedRange<Double>]
    public let extremes: HeartRateExtremes
}

/// Where a finished workout's rows are on its heart rate line.
extension [FinishedItem] {
    /// The parts of the workout `item` took, from its first set to its last: one, or more where it
    /// was gone back to after another exercise. The sets of its superset between its own are part
    /// of it, as its rounds are one stretch.
    func stretches(
        of item: FinishedItem.ID,
        on spans: [HeartRateSpan],
    ) -> [ClosedRange<Double>] {
        guard let index = firstIndex(where: { $0.id == item }) else { return [] }
        let partners = superset(at: index)
        var stretches: [ClosedRange<Double>] = []
        var goesOn = false
        for span in spans {
            if self[index].did(span) {
                if goesOn, let last = stretches.popLast() {
                    stretches.append(last.lowerBound ... Swift.max(span.end, last.upperBound))
                } else {
                    stretches.append(span.start ... span.end)
                }
                goesOn = true
            } else if !partners.contains(where: { $0.did(span) }) {
                goesOn = false
            }
        }
        return stretches
    }

    /// The row whose time `place` is: that of the set then, or of the one last done, whose rest it
    /// is; before any, the first done.
    public func item(at place: Double, on spans: [HeartRateSpan]) -> FinishedItem.ID? {
        guard let span = spans.last(where: { $0.start <= place }) ?? spans.first else { return nil }
        return first { $0.did(span) }?.id
    }

    /// The sets of `item` itself.
    func spans(of item: FinishedItem.ID, in spans: [HeartRateSpan]) -> [HeartRateSpan] {
        first { $0.id == item }.map { spans.filter($0.did) } ?? []
    }

    /// Those of `readings` in the time `item` took, from its first set to its last and the rests
    /// between, but for the sets of another exercise there; or for one so short there are none, the
    /// nearest, if that is near.
    func readings(
        of item: FinishedItem.ID,
        in readings: HeartRateReadings,
        on spans: [HeartRateSpan],
    ) -> [HeartRate] {
        let time = ownTime(of: item, on: spans)
        let own = readings.readings.filter { reading in
            let place = readings.place(of: reading.at)
            return time.contains { $0.contains(place) }
        }
        guard own.isEmpty, let end = time.last?.upperBound else { return own }
        return readings.nearest(to: end).map { [$0] } ?? []
    }

    /// `stretches(of:on:)` without the sets of another exercise in them, as its superset's.
    private func ownTime(
        of item: FinishedItem.ID,
        on spans: [HeartRateSpan],
    ) -> [ClosedRange<Double>] {
        guard let row = first(where: { $0.id == item }) else { return [] }
        let others = spans.filter { !row.did($0) }
        return stretches(of: item, on: spans).flatMap { stretch in
            var (time, start) = ([ClosedRange<Double>](), stretch.lowerBound)
            for other in others where start <= other.start && other.start < stretch.upperBound {
                time.append(start ... other.start)
                start = other.end
            }
            return time + (start <= stretch.upperBound ? [start ... stretch.upperBound] : [])
        }
        .filter { $0.lowerBound < $0.upperBound }
    }

    /// How many points an exercise's own line is drawn from, about: it is small.
    private static let rowPoints = 48

    /// The heart rate of `item` alone, from the start of its own time to its end, the parts of it
    /// side by side, a little apart, where another exercise came between; nil with too little read
    /// to draw.
    public func heartRate(
        of item: FinishedItem.ID,
        in readings: HeartRateReadings,
        on spans: [HeartRateSpan],
    ) -> ExerciseHeartRate? {
        let time = ownTime(of: item, on: spans)
        let length = time.reduce(0) { $0 + $1.upperBound - $1.lowerBound }
        guard length > 0, let extremes = extremes(of: item, in: readings, on: spans)
        else { return nil }
        let gap = 0.2 / Double(Swift.max(time.count - 1, 7))
        let share = (1 - gap * Double(time.count - 1)) / length
        let scale = HeartRateScale(
            extremes.low.beatsPerMinute ... extremes.high.beatsPerMinute,
        )
        let sets = self.spans(of: item, in: spans)
        var (runs, placed) = ([[HeartRateLine.Point]](), [ClosedRange<Double>]())
        var start = 0.0
        for part in time {
            let place = { (at: Double) in
                start + (at.clamped(to: part) - part.lowerBound) * share
            }
            let own = readings.part(part)
            let ends = [own.readings.first, own.readings.last]
            runs += own
                .thinnedRuns(
                    to: Swift.max(
                        Int(Double(Self.rowPoints) * (part.upperBound - part.lowerBound) / length),
                        2,
                    ),
                ) { $0 == extremes.high || $0 == extremes.low || ends.contains($0) }
                .map { run in
                    run.map {
                        .init(at: place($0.at), level: scale.level($0.beats), beats: $0.beats)
                    }
                }
            placed += sets.filter { $0.start < part.upperBound && $0.end > part.lowerBound }
                .map { place($0.start) ... place($0.end) }
            start = place(part.upperBound) + gap
        }
        guard runs.contains(where: { $0.count > 1 }) else { return nil }
        return ExerciseHeartRate(
            line: HeartRateLine(range: scale.range, runs: runs),
            sets: placed,
            extremes: extremes,
        )
    }

    /// The highest and the lowest of `readings(of:in:on:)`, each the first of any as high or low;
    /// nil with none. The first set begins as the rest before it ends, so a low there is how
    /// rested it was begun, not the exercise before's.
    public func extremes(
        of item: FinishedItem.ID,
        in readings: HeartRateReadings,
        on spans: [HeartRateSpan],
    ) -> HeartRateExtremes? {
        let own = self.readings(of: item, in: readings, on: spans)
        guard let high = own.max(by: { $0.beatsPerMinute < $1.beatsPerMinute }),
              let low = own.min(by: { $0.beatsPerMinute < $1.beatsPerMinute })
        else { return nil }
        return HeartRateExtremes(high: high, low: low)
    }

    /// The rows of the superset the row at `index` is in, itself included.
    private func superset(at index: Int) -> ArraySlice<FinishedItem> {
        var (first, last) = (index, index)
        while first > startIndex, self[first - 1].joinsNext {
            first -= 1
        }
        while last + 1 < endIndex, self[last].joinsNext {
            last += 1
        }
        return self[first ... last]
    }
}
