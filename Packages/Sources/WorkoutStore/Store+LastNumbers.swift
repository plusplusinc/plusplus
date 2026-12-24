import Foundation
import SwiftData

extension Store {
    /// The numbers each exercise was last set at in any workout, by its id; none for one never
    /// set. With two of one exercise, as sync could leave, the later counts.
    public func lastNumbers() throws -> [Exercise.ID: LastNumbers] {
        try storedLastNumbers(#Predicate { _ in true }).mapValues(\.lastNumbers)
    }

    /// The rows `isWanted` picks, by exercise, the later of two.
    private func storedLastNumbers(
        _ isWanted: Predicate<StoredLastNumbers>,
    ) throws -> [Exercise.ID: StoredLastNumbers] {
        try Dictionary(
            modelContext.fetch(FetchDescriptor(
                predicate: isWanted,
                sortBy: [SortDescriptor(\.setAt, order: .reverse)],
            )).map { ($0.exerciseID, $0) },
            uniquingKeysWith: { later, _ in later },
        )
    }

    /// Writes each exercise's numbers over any stored, in its caller's save, as last set on a row
    /// of `workout`.
    func write(_ lastNumbers: [Exercise.ID: LastNumbers], setIn workout: Workout) throws {
        guard !lastNumbers.isEmpty else { return }
        let ids = Array(lastNumbers.keys)
        let stored = try storedLastNumbers(#Predicate { ids.contains($0.exerciseID) })
        for (id, last) in lastNumbers {
            let target = stored[id] ?? {
                let new = StoredLastNumbers(exerciseID: id)
                modelContext.insert(new)
                return new
            }()
            let row = workout.exercises.first { $0.exercise.id == id }
            target.write(last, for: row?.exercise)
        }
    }

    /// Deletes what is kept of the exercise `id`, in its caller's save.
    func deleteLastNumbers(of id: Exercise.ID) throws {
        for stored in try modelContext.fetch(FetchDescriptor<StoredLastNumbers>(
            predicate: #Predicate { $0.exerciseID == id },
        )) {
            modelContext.delete(stored)
        }
    }
}

extension StoredLastNumbers {
    var lastNumbers: LastNumbers {
        LastNumbers(
            numbers: PlanNumbers(
                sets: sets,
                reps: reps,
                seconds: seconds,
                weight: Weight(stored: weight, unit: weightUnit),
                repsBySet: Self.bySet(setReps),
                secondsBySet: Self.bySet(setSeconds),
                distance: Distance(stored: distance, unit: distanceUnit),
                distanceBySet: Self.bySet(setDistances),
                weightBySet: Self.bySet(setWeights),
            ),
            setAt: setAt,
        )
    }

    /// Sets only the fields that changed. A measure's numbers, or a weight, that `last` has none
    /// of stay as stored, as do a weight and a distance this build can't read while `last` has
    /// what they read as for `exercise`.
    func write(_ last: LastNumbers, for exercise: Exercise?) {
        let numbers = last.numbers
        let reads = exercise.map { lastNumbers.numbers.reads(numbers, for: $0) }
        update(\.setAt, to: last.setAt)
        update(\.sets, to: numbers.sets)
        if let reps = numbers.reps {
            update(\.reps, to: reps)
            update(\.setReps, to: Self.stored(numbers.repsBySet))
        }
        if let seconds = numbers.seconds {
            update(\.seconds, to: seconds)
            update(\.setSeconds, to: Self.stored(numbers.secondsBySet))
        }
        if let distance = numbers.distance, self.distance == nil || reads?.distance != true {
            update(\.distance, to: distance.amount)
            update(\.distanceUnit, to: distance.unit.rawValue)
            update(\.setDistances, to: Self.stored(numbers.distanceBySet))
        }
        if let weight = numbers.weight, self.weight == nil || reads?.weight != true {
            update(\.weight, to: weight.amount)
            update(\.weightUnit, to: weight.unit.rawValue)
            update(\.setWeights, to: Self.stored(numbers.weightBySet))
        }
    }

    private static func bySet<Value>(_ stored: [Value]?) -> SetValues<Value> {
        SetValues(isVariable: stored != nil, values: stored ?? [])
    }

    private static func stored<Value>(_ bySet: SetValues<Value>) -> [Value]? {
        bySet.isVariable ? bySet.values : nil
    }
}
