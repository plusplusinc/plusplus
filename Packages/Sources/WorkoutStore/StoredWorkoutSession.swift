import Foundation
import OSLog
import SwiftData

/// The stored shape of a time through a workout, `WorkoutSession`, and of its sets. The class
/// names will be CloudKit record types once sync is on.
typealias StoredWorkoutSession = StoreSchemaV36.StoredWorkoutSession
typealias StoredLoggedSet = StoreSchemaV36.StoredLoggedSet

extension StoredWorkoutSession {
    /// Writes every field, setting only those that differ, so an unchanged session stays clean.
    /// Its sets are written by the store, which diffs them by id.
    func write(_ workoutSession: WorkoutSession) {
        update(\.workoutID, to: workoutSession.workoutID)
        update(\.workoutName, to: workoutSession.workoutName)
        update(\.subroutineID, to: workoutSession.subroutineID)
        update(\.startedAt, to: workoutSession.startedAt)
        update(\.pausedAt, to: workoutSession.pausedAt)
        update(\.pausedSeconds, to: workoutSession.pausedSeconds)
        update(\.endedAt, to: workoutSession.endedAt)
        update(\.countRowID, to: workoutSession.count?.set.row)
        update(\.countRound, to: workoutSession.count?.set.round)
        update(\.countSide, to: workoutSession.count?.set.side?.rawValue)
        update(\.countStartClock, to: workoutSession.count?.startClock)
        update(\.countAdded, to: workoutSession.count?.added ?? 0)
        let own = workoutSession.ownNumbers
        update(\.ownRowID, to: own?.set.row)
        update(\.ownRound, to: own?.set.round)
        update(\.ownSide, to: own?.set.side?.rawValue)
        // Each value apart, nil where the set follows its plan's.
        let ownTarget = own?.target
            .map { StoredLoggedSet.fields(SetNumbers(target: $0, weight: nil)) }
        update(\.ownReps, to: ownTarget?.reps)
        update(\.ownSeconds, to: ownTarget?.seconds)
        update(\.ownDistance, to: ownTarget?.distance?.amount)
        update(\.ownDistanceUnit, to: ownTarget?.distance?.unit.rawValue)
        update(\.ownWeight, to: own?.weight?.amount)
        update(\.ownWeightUnit, to: own?.weight?.unit.rawValue)
        update(\.jumpRowID, to: workoutSession.jump?.row)
        update(\.jumpRound, to: workoutSession.jump?.round)
        update(\.jumpSide, to: workoutSession.jump?.side?.rawValue)
        // A stored pause list or type it couldn't read, as from a newer version, read as none
        // and is left as it is, as `healthWorkoutID` is, unless the workout now has its own.
        if !workoutSession.pauses.isEmpty || pauses != nil {
            let pauseTimes = workoutSession.pauses.flatMap { [$0.start, $0.end] }
            update(\.pauseTimes, to: pauseTimes.isEmpty ? nil : pauseTimes)
        }
        update(\.healthActivity, to: workoutSession.healthActivity)
        // Not `healthWorkoutID`: only `Store.markInHealth` sets it, so a save from a copy read
        // before it was kept never clears it; only a save asked to owe Health again does.
    }

    /// Each kept pause, none when nothing is stored; nil when the stored times don't pair
    /// up, each pause's start at or before its end. Their order across pauses is
    /// `WorkoutSession.healthWithheld`'s to judge.
    private var pauses: [DateInterval]? {
        guard let pauseTimes else { return [] }
        guard pauseTimes.count.isMultiple(of: 2) else { return nil }
        let pairs = stride(from: 0, to: pauseTimes.count, by: 2).map {
            (pauseTimes[$0], pauseTimes[$0 + 1])
        }
        guard pairs.allSatisfy({ $0 <= $1 }) else { return nil }
        return pairs.map { DateInterval(start: $0, end: $1) }
    }

    /// The count under way, when its row, round, and start clock are all stored.
    private var count: SetCount? {
        guard let countRowID, let countRound, let countStartClock else { return nil }
        let set = PlannedSet(
            row: countRowID,
            round: countRound,
            side: countSide.flatMap(Side.init(rawValue:)),
        )
        return SetCount(set: set, startClock: countStartClock, added: countAdded)
    }

    /// The set's own numbers, when their row, round, and a target or a weight are stored; a
    /// weight or a distance in an unknown unit reads as none of the numbers.
    private var ownNumbers: SetOwnNumbers? {
        guard let ownRowID, let ownRound else { return nil }
        let weight = StoredLoggedSet.storedWeight(ownWeight, ownWeightUnit)
        let distance = Distance(stored: ownDistance, unit: ownDistanceUnit)
        guard (weight == nil) == (ownWeight == nil), (distance == nil) == (ownDistance == nil)
        else { return nil }
        let own = SetOwnNumbers(
            set: PlannedSet(
                row: ownRowID,
                round: ownRound,
                side: ownSide.flatMap(Side.init(rawValue:)),
            ),
            target: StoredLoggedSet.storedTarget(ownReps, ownSeconds, distance),
            weight: weight,
        )
        return own.isEmpty ? nil : own
    }

    /// The set jumped to, when its row and round are stored.
    private var jump: PlannedSet? {
        guard let jumpRowID, let jumpRound else { return nil }
        return PlannedSet(
            row: jumpRowID,
            round: jumpRound,
            side: jumpSide.flatMap(Side.init(rawValue:)),
        )
    }

    /// The workout session, its sets in the order logged; a set it can't read is left out.
    var workoutSession: WorkoutSession {
        var workoutSession = WorkoutSession(
            id: id,
            workoutID: workoutID ?? UUID(),
            workoutName: workoutName,
            startedAt: startedAt,
            pausedAt: pausedAt,
            pausedSeconds: pausedSeconds,
            pauses: pauses ?? [],
            endedAt: endedAt,
            sets: (sets ?? []).sorted { $0.position < $1.position }.compactMap(\.loggedSet),
            count: count,
            ownNumbers: ownNumbers,
            healthActivity: healthActivity.flatMap(HealthActivity.init(rawValue:)),
        )
        workoutSession.healthWorkoutID = healthWorkoutID
        workoutSession.jump = jump
        workoutSession.subroutineID = subroutineID
        return workoutSession
    }
}

extension StoredLoggedSet {
    /// Writes every field of `set`, logged `position`th, setting only those that differ. A weight
    /// in a unit this build doesn't know reads as none, and stays until the set has one here.
    func write(_ set: LoggedSet, position: Int) {
        update(\.rowID, to: set.row)
        update(\.exerciseID, to: set.exerciseID)
        update(\.exerciseName, to: set.exerciseName)
        update(\.position, to: position)
        update(\.round, to: set.round)
        update(\.side, to: set.side?.rawValue)
        let done = Self.fields(set.numbers)
        update(\.reps, to: done.reps)
        update(\.seconds, to: done.seconds)
        update(\.distance, to: done.distance?.amount)
        update(\.distanceUnit, to: done.distance?.unit.rawValue)
        if Self.storedWeight(weight, weightUnit) != set.numbers.weight {
            update(\.weight, to: done.weight)
            update(\.weightUnit, to: done.unit)
        }
        let planned = Self.fields(set.plannedNumbers)
        update(\.plannedReps, to: planned.reps)
        update(\.plannedSeconds, to: planned.seconds)
        update(\.plannedDistance, to: planned.distance?.amount)
        update(\.plannedDistanceUnit, to: planned.distance?.unit.rawValue)
        if Self.storedWeight(plannedWeight, plannedWeightUnit) != set.plannedNumbers.weight {
            update(\.plannedWeight, to: planned.weight)
            update(\.plannedWeightUnit, to: planned.unit)
        }
        update(\.loggedAt, to: set.loggedAt)
        update(\.clockWhenLogged, to: set.clockWhenLogged)
        update(\.restAdjustment, to: set.restAdjustment)
        update(\.timeAdded, to: set.timeAdded)
        update(\.restSkippedAt, to: set.restSkippedAt)
        update(\.sectionID, to: set.section?.id)
        update(\.sectionName, to: set.section?.name)
    }

    /// A set's target and weight, as the stored fields hold them.
    fileprivate struct Fields {
        var reps: Int?
        var seconds: Int?
        var distance: Distance?
        var weight: Double?
        var unit: String?
    }

    fileprivate static func fields(_ numbers: SetNumbers) -> Fields {
        var fields = Fields(weight: numbers.weight?.amount, unit: numbers.weight?.unit.rawValue)
        switch numbers.target {
        case let .reps(count): fields.reps = count
        case let .time(time): fields.seconds = time
        case let .distance(distance): fields.distance = distance
        }
        return fields
    }

    private var doneTarget: SetTarget? {
        Self.storedTarget(reps, seconds, Distance(stored: distance, unit: distanceUnit))
    }

    private var plannedTarget: SetTarget? {
        Self.storedTarget(
            plannedReps,
            plannedSeconds,
            Distance(stored: plannedDistance, unit: plannedDistanceUnit),
        )
    }

    /// Whether the set reads as a logged set: it has a row, and a target, done and planned.
    var isReadable: Bool {
        rowID != nil && doneTarget != nil && plannedTarget != nil
    }

    /// The set, or nil, logged, when it has no row or no target to read.
    var loggedSet: LoggedSet? {
        guard let rowID, let target = doneTarget, let plannedTarget else {
            Logger.storage.error("Skipped a logged set with no row, or no reps, time, or distance")
            return nil
        }
        var set = LoggedSet(
            id: id,
            row: rowID,
            exerciseID: exerciseID,
            exerciseName: exerciseName,
            round: round,
            side: side.flatMap(Side.init(rawValue:)),
            numbers: SetNumbers(target: target, weight: Self.storedWeight(weight, weightUnit)),
            plannedNumbers: SetNumbers(
                target: plannedTarget,
                weight: Self.storedWeight(plannedWeight, plannedWeightUnit),
            ),
            loggedAt: loggedAt,
            section: sectionID.map { WorkoutSection(id: $0, name: sectionName ?? "") },
        )
        set.clockWhenLogged = clockWhenLogged
        set.restAdjustment = restAdjustment
        set.timeAdded = timeAdded
        set.restSkippedAt = restSkippedAt
        return set
    }

    fileprivate static func storedTarget(
        _ reps: Int?,
        _ seconds: Int?,
        _ distance: @autoclosure () -> Distance?,
    ) -> SetTarget? {
        reps.map(SetTarget.reps) ?? seconds.map { .time(seconds: $0) }
            ?? distance().map(SetTarget.distance)
    }

    fileprivate static func storedWeight(_ amount: Double?, _ unit: String?) -> Weight? {
        guard let amount, let unit = unit.flatMap(WeightUnit.init(rawValue:)) else { return nil }
        return Weight(amount, unit)
    }
}
