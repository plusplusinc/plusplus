import Foundation

// The link's own Codable shapes for the domain's values, mapped both ways, so the stored types
// stay free of a wire format and the wire can change apart from them.

/// A workout's plan as the Watch needs it: each row's exercise by what it counts (name, per
/// side, load), not by the phone's list, so a created or customized exercise reads the same;
/// rests in seconds, as the phone works them out now.
public struct WirePlan: Codable, Equatable, Sendable {
    public struct Row: Codable, Equatable, Sendable {
        var id: UUID
        var exerciseID: String
        var name: String
        var isPerSide: Bool
        var load: String?
        var sets: Int
        var target: WireTarget
        /// In the unit the phone shows it in, which the Watch shows the row's logged sets in too.
        var weight: WireWeight?
        /// Each set's own reps or seconds, as `target` is, the first set's first, where they are
        /// Variable; nil, and left out of the message, where every set takes `target`. A Watch
        /// build without the field shows `target` for every set, and its log, sent with no
        /// numbers, the phone logs at the set's own; so the wire's version stays, and no set
        /// logged between two installs is dropped.
        var setTargets: [Int]?
        /// Each set's own distance, in `target`'s unit, likewise.
        var setDistances: [Double]?
        /// Each set's own weight, in `weight`'s unit, likewise.
        var setWeights: [Double]?
        // The heart rate a ride is held to, in beats a minute, a zone's as the phone reads it now;
        // both nil, and left out, for none. A build without them ignores them.
        var heartRateLow: Int?
        var heartRateHigh: Int?
        var rest: Int
        var supersetID: UUID?
        var roundRest: Int?
        /// Which of the plan's `sections` it is in.
        var sectionID: UUID?

        /// The plan these numbers spell, its rest set by hand to the seconds it came as.
        var plan: ExercisePlan {
            var plan = ExercisePlan(
                sets: sets,
                target: target.target,
                weight: weight?.weight,
                rest: .byHand(seconds: rest),
            )
            if let setTargets {
                let bySet = SetValues(isVariable: true, values: setTargets)
                if plan.target.isTime {
                    plan.secondsBySet = bySet
                } else {
                    plan.repsBySet = bySet
                }
            }
            if let setDistances {
                plan.distanceBySet = SetValues(isVariable: true, values: setDistances)
            }
            if let setWeights {
                plan.weightBySet = SetValues(isVariable: true, values: setWeights)
            }
            if heartRateLow != nil || heartRateHigh != nil {
                plan.heartRateTarget =
                    .range(HeartRateRange(low: heartRateLow, high: heartRateHigh))
            }
            return plan
        }
    }

    var id: UUID
    var name: String
    var rows: [Row]
    /// Its sections, in order; nil, and left out, for none. A Watch build without them ignores
    /// them and shows none, and the phone puts that Watch's sets in the sections it has.
    var sections: [WireSection]?

    init(_ workout: Workout, zones: [HeartRateRange] = []) {
        id = workout.id
        name = workout.name
        sections = workout.sections.isEmpty ? nil : workout.sections.map(WireSection.init)
        rows = workout.exercises.map { row in
            let setTargets = row.isVariable(.target) ? row.plannedSets.amounts(of: .target) : nil
            let isDistance = row.plan.target.measure == .distance
            let heartRate = row.plan.heartRateTarget?.range(in: zones)
            return Row(
                id: row.id,
                exerciseID: row.exercise.id,
                name: row.exercise.name,
                isPerSide: row.exercise.isPerSide,
                load: row.exercise.load.map { "\($0)" },
                sets: row.plan.sets,
                target: WireTarget(row.shownTarget),
                weight: row.shownWeight.map(WireWeight.init),
                setTargets: isDistance ? nil : setTargets?.map { Int($0) },
                setDistances: isDistance ? setTargets : nil,
                setWeights: row.isVariable(.weight) ? row.plannedSets.amounts(of: .weight) : nil,
                heartRateLow: heartRate?.low,
                heartRateHigh: heartRate?.high,
                rest: row.rest,
                supersetID: row.supersetID,
                roundRest: workout.restAfterRound(of: row.id),
                sectionID: row.sectionID,
            )
        }
    }

    /// The workout, its rests set by hand to the seconds they came as.
    public var workout: Workout {
        let exercises = rows.map { row in
            WorkoutExercise(
                id: row.id,
                exercise: Exercise(
                    id: row.exerciseID,
                    name: row.name,
                    level: nil,
                    muscleGroups: [],
                    plan: ExercisePlan(sets: row.sets, target: row.target.target),
                    load: row.load.flatMap(Load.init(wire:)),
                    perSide: row.isPerSide,
                    tags: .groupOnly,
                ).weighed(in: row.weight?.weight.unit).measured(in: row.target.unit),
                plan: row.plan,
                supersetID: row.supersetID,
                roundRest: row.roundRest.map { Rest.byHand(seconds: $0) } ?? .neverSet,
                sectionID: row.sectionID,
            )
        }
        var workout = Workout(
            id: id,
            name: name,
            exercises: exercises,
            sections: (sections ?? []).map(\.section),
        )
        workout.normalizeSections()
        return workout
    }
}

/// A section: a workout's, or the one a set was logged in.
public struct WireSection: Codable, Equatable, Sendable {
    var id: UUID
    /// Empty where it has none.
    var name: String

    init(_ section: WorkoutSection) {
        id = section.id
        name = section.name
    }

    var section: WorkoutSection {
        WorkoutSection(id: id, name: name)
    }
}

extension Load {
    init?(wire: String) {
        switch wire {
        case "single": self = .single
        case "pair": self = .pair
        case "bar": self = .bar
        default: return nil
        }
    }
}

public struct WireTarget: Codable, Equatable, Sendable {
    var reps: Int?
    var seconds: Int?
    /// A distance and `DistanceUnit`'s raw value, both or neither. A build without them reads a
    /// distance as 0 reps, which fits no distance's plan (`SetNumbers.fits(_:)`), so the phone
    /// logs that Watch's sets at their own distances and drops its changes to their numbers.
    var distance: Double?
    var distanceUnit: String?

    init(_ target: SetTarget) {
        switch target {
        case let .reps(reps): self.reps = reps
        case let .time(seconds): self.seconds = seconds
        case let .distance(distance):
            self.distance = distance.amount
            distanceUnit = distance.unit.rawValue
        }
    }

    var unit: DistanceUnit? {
        distanceUnit.flatMap(DistanceUnit.init(rawValue:))
    }

    var target: SetTarget {
        if let distance, let unit {
            return .distance(Distance(distance, unit))
        }
        return seconds.map { .time(seconds: $0) } ?? .reps(reps ?? 0)
    }
}

extension SetNumbers {
    /// The numbers a wire target and weight spell.
    init(_ target: WireTarget, _ weight: WireWeight?) {
        self.init(target: target.target, weight: weight?.weight)
    }
}

public struct WireWeight: Codable, Equatable, Sendable {
    var amount: Double
    var unit: String

    init(_ weight: Weight) {
        amount = weight.amount
        unit = weight.unit.rawValue
    }

    var weight: Weight {
        Weight(amount, WeightUnit(rawValue: unit) ?? .pounds)
    }
}

public struct WireSet: Codable, Equatable, Sendable {
    var row: UUID
    var round: Int
    var side: String?

    init(_ set: PlannedSet) {
        row = set.row
        round = set.round
        side = set.side?.rawValue
    }

    var planned: PlannedSet {
        PlannedSet(row: row, round: round, side: side.flatMap(Side.init(rawValue:)))
    }
}

public struct WireCount: Codable, Equatable, Sendable {
    var set: WireSet
    var startClock: Double
    var added: Int

    init(_ count: SetCount) {
        set = WireSet(count.set)
        startClock = count.startClock
        added = count.added
    }

    var count: SetCount {
        SetCount(set: set.planned, startClock: startClock, added: added)
    }
}

/// A logged set, every field but none the Watch has no use for.
public struct WireLogged: Codable, Equatable, Sendable {
    var id: UUID
    var set: WireSet
    var exerciseID: String
    var exerciseName: String?
    var target: WireTarget
    var weight: WireWeight?
    var plannedTarget: WireTarget
    var plannedWeight: WireWeight?
    var loggedAt: Date
    var clockWhenLogged: Double?
    var restAdjustment: Int
    var restSkippedAt: Double?
    var timeAdded: Int
    /// Nil, and left out, without one, and from a build before sections.
    var section: WireSection?

    init(_ logged: LoggedSet) {
        id = logged.id
        set = WireSet(logged.planned)
        exerciseID = logged.exerciseID
        exerciseName = logged.exerciseName
        target = WireTarget(logged.numbers.target)
        weight = logged.numbers.weight.map(WireWeight.init)
        plannedTarget = WireTarget(logged.plannedNumbers.target)
        plannedWeight = logged.plannedNumbers.weight.map(WireWeight.init)
        loggedAt = logged.loggedAt
        clockWhenLogged = logged.clockWhenLogged
        restAdjustment = logged.restAdjustment
        restSkippedAt = logged.restSkippedAt
        timeAdded = logged.timeAdded
        section = logged.section.map(WireSection.init)
    }

    var logged: LoggedSet {
        let planned = set.planned
        var logged = LoggedSet(
            id: id,
            row: planned.row,
            exerciseID: exerciseID,
            exerciseName: exerciseName,
            round: planned.round,
            side: planned.side,
            numbers: SetNumbers(target, weight),
            plannedNumbers: SetNumbers(plannedTarget, plannedWeight),
            loggedAt: loggedAt,
            section: section?.section,
        )
        logged.clockWhenLogged = clockWhenLogged
        logged.restAdjustment = restAdjustment
        logged.restSkippedAt = restSkippedAt
        logged.timeAdded = timeAdded
        return logged
    }
}

/// A workout session, every field but its Apple Health ones, which stay on the phone.
public struct WireSession: Codable, Equatable, Sendable {
    var id: UUID
    var workoutID: UUID
    var workoutName: String
    var startedAt: Date
    var pausedAt: Date?
    var pausedSeconds: Double
    var pauses: [DateInterval]
    var endedAt: Date?
    var sets: [WireLogged]
    var count: WireCount?
    /// The current set's own numbers (`WorkoutSession.ownNumbers`), left out when nil, so a
    /// session with none encodes as before. A build without the field ignores it: its page shows
    /// the plan's numbers, and its log, sent with no numbers, the phone logs at the set's own.
    var own: WireOwn?
    /// Where the person jumped (`WorkoutSession.jump`), left out when nil. A Watch build without
    /// the field stays on the plan's next set, whose log the phone keeps.
    var jump: WireSet?
    /// When the person last kept going with it left open (`WorkoutSession.keptGoingAt`), so the
    /// wrist's Finish ends it where the phone's would.
    var keptGoingAt: Date?

    init(_ session: WorkoutSession) {
        id = session.id
        workoutID = session.workoutID
        workoutName = session.workoutName
        startedAt = session.startedAt
        pausedAt = session.pausedAt
        pausedSeconds = session.pausedSeconds
        pauses = session.pauses
        endedAt = session.endedAt
        sets = session.sets.map(WireLogged.init)
        count = session.count.map(WireCount.init)
        own = session.ownNumbers.map(WireOwn.init)
        jump = session.jump.map(WireSet.init)
        keptGoingAt = session.keptGoingAt
    }

    public var session: WorkoutSession {
        var session = WorkoutSession(
            id: id,
            workoutID: workoutID,
            workoutName: workoutName,
            startedAt: startedAt,
            pausedAt: pausedAt,
            pausedSeconds: pausedSeconds,
            pauses: pauses,
            endedAt: endedAt,
            sets: sets.map(\.logged),
            count: count?.count,
            ownNumbers: own?.own,
        )
        session.keptGoingAt = keptGoingAt
        session.jump = jump?.planned
        return session
    }
}

/// A heart rate reading, at the Watch's own time for it.
public struct WireHeartRate: Codable, Equatable, Sendable {
    var beatsPerMinute: Double
    var at: Date

    public init(_ reading: HeartRate) {
        beatsPerMinute = reading.beatsPerMinute
        at = reading.at
    }

    public var reading: HeartRate {
        HeartRate(beatsPerMinute: beatsPerMinute, at: at)
    }
}

/// A set's own numbers, as the current set holds them: each value left out where the set
/// follows its plan's.
public struct WireOwn: Codable, Equatable, Sendable {
    var set: WireSet
    var target: WireTarget?
    var weight: WireWeight?

    init(_ own: SetOwnNumbers) {
        set = WireSet(own.set)
        target = own.target.map(WireTarget.init)
        weight = own.weight.map(WireWeight.init)
    }

    /// Nil where neither value is sent.
    var own: SetOwnNumbers? {
        let own = SetOwnNumbers(set: set.planned, target: target?.target, weight: weight?.weight)
        return own.isEmpty ? nil : own
    }
}
