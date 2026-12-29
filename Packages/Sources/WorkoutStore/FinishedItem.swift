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

/// Where a finished workout's rows are on its heart rate line.
extension [FinishedItem] {
    /// The parts of the workout `item` took, from its first set to its last: one, or more where it
    /// was gone back to after another exercise. The sets of its superset between its own are part
    /// of it, as its rounds are one stretch.
    public func stretches(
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
    public func spans(of item: FinishedItem.ID, in spans: [HeartRateSpan]) -> [HeartRateSpan] {
        first { $0.id == item }.map { spans.filter($0.did) } ?? []
    }

    /// Those of `readings` in the time `item` took, from its first set to its last and the rests
    /// between, but for the sets of another exercise there; or for one so short there are none, the
    /// nearest, if that is near.
    public func readings(
        of item: FinishedItem.ID,
        in readings: HeartRateReadings,
        on spans: [HeartRateSpan],
    ) -> [HeartRate] {
        guard let row = first(where: { $0.id == item }) else { return [] }
        let others = spans.filter { !row.did($0) }
        let stretches = stretches(of: item, on: spans)
        let own = readings.readings.filter { reading in
            let place = readings.place(of: reading.at)
            return stretches.contains { $0.contains(place) }
                && !others.contains { $0.start < place && place < $0.end }
        }
        guard own.isEmpty, let end = stretches.last?.upperBound else { return own }
        return readings.nearest(to: end).map { [$0] } ?? []
    }

    /// The rows of the superset `item` is in, itself included.
    func superset(of item: FinishedItem.ID) -> ArraySlice<FinishedItem> {
        firstIndex { $0.id == item }.map(superset(at:)) ?? []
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
