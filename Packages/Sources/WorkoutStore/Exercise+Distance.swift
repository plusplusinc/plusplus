/// How an exercise covers ground, by its equipment: the unit its distances read in, where they
/// start, and how fast it is taken to go. The one place that says any of the three.
enum Course: Sendable {
    /// A run, and anything but the built-in walks with none of the kit below.
    case foot
    /// The built-in walks: a run's units and start, at a walk's pace.
    case walk
    case bike
    case rower

    init(equipment: Set<Equipment>) {
        self = if equipment.contains(.rowingMachine) {
            .rower
        } else if !equipment.isDisjoint(with: [.exerciseBike, .bicycle]) {
            .bike
        } else {
            .foot
        }
    }

    /// The unit its distances read and step in, with `app` the app's unit: miles with pounds and
    /// kilometers with kilograms, but meters on a rowing machine either way, as its screen counts.
    func unit(app: WeightUnit) -> DistanceUnit {
        switch (self, app) {
        case (.rower, _): .meters
        case (_, .pounds): .miles
        case (_, .kilograms): .kilometers
        }
    }

    /// Where a new row's distance starts.
    func start(app: WeightUnit) -> Distance {
        let amount: Double = switch (self, app) {
        case (.foot, .pounds), (.walk, .pounds): 1
        case (.foot, .kilograms), (.walk, .kilograms): 2
        case (.bike, .pounds): 5
        case (.bike, .kilograms): 10
        case (.rower, _): 500
        }
        return Distance(amount, unit(app: app))
    }

    /// An easy pace, for estimating how long a set takes: about 10 minutes a mile running, 20
    /// walking, 20 km an hour on a bike, and 2:30 for 500 m on a rowing machine.
    private var secondsPerKilometer: Double {
        switch self {
        case .foot: 375
        case .walk: 750
        case .bike: 180
        case .rower: 300
        }
    }

    func seconds(for distance: Distance) -> Int {
        Int((distance.meters / 1000 * secondsPerKilometer).rounded())
    }
}

extension ExercisePlan {
    /// One set of a distance, as an exercise ships or is derived with. How far is its course's to
    /// say once the app's unit is known (`Exercise.defaultPlan(in:)`).
    static func coveringGround(rest: Rest = .neverSet) -> Self {
        Self(sets: 1, target: .distance(Course.foot.start(app: .pounds)), rest: rest)
    }
}

extension Exercise {
    /// The built-in runs' and walks' ids: with no equipment, nothing else tells a run from a
    /// jumping jack, nor one on a treadmill from a walk on it.
    static let runningID = "running"
    static let walkingID = "walking"
    static let treadmillRunID = "treadmill-run"
    static let treadmillWalkID = "treadmill-walk"
    static let runIDs: Set<ID> = [runningID, treadmillRunID]
    static let walkIDs: Set<ID> = [walkingID, treadmillWalkID]

    /// What its distances go by. A built-in's is the one it shipped with, so a row on a machine of
    /// one's own still reads in meters; Apple Health goes by the equipment it has now instead.
    var course: Course {
        Self.walkIDs.contains(id)
            ? .walk : Course(equipment: (Self.builtIn(id: id) ?? self).equipment)
    }

    /// Whether it may be done outdoors, which the app doesn't ask: a run, a walk, a ride on a
    /// bicycle, and anything else that covers ground on no machine. By the equipment it has now.
    var mayBeOutdoors: Bool {
        guard !equipment.contains(.treadmill) else { return false }
        return equipment.contains(.bicycle) || Course(equipment: equipment) == .foot
            && (Self.runIDs.union(Self.walkIDs).contains(id) || settings.measure == .distance)
    }

    /// About how long a set of `target` takes, in seconds: a rep `WorkoutSummary.secondsPerRep`,
    /// a timed set its time, and a distance its course's pace.
    func estimatedSeconds(of target: SetTarget) -> Int {
        switch target {
        case let .reps(reps): reps * WorkoutSummary.secondsPerRep
        case let .time(seconds): seconds
        case let .distance(distance): course.seconds(for: distance)
        }
    }
}

extension ExerciseList {
    /// The unit a weight of the exercise `id` reads in now, the app's for one since deleted; nil
    /// outside the app's own list, where each reads in its own.
    func weightUnit(for id: Exercise.ID) -> WeightUnit? {
        exercise(id: id)?.weightUnit ?? equipment.appWeightUnit
    }

    /// The unit a distance logged of the exercise `id` reads in now; nil for a set of anything
    /// else, and outside the app's own list, where each reads in its own. One since deleted has
    /// no course left to ask, so meters stay meters and the rest read as a run's do.
    func distanceUnit(for id: Exercise.ID, logged target: SetTarget) -> DistanceUnit? {
        guard let unit = target.distanceUnit else { return nil }
        if let exercise = exercise(id: id) {
            return exercise.distanceUnit
        }
        return unit == .meters ? unit : equipment.appWeightUnit.map(Course.foot.unit(app:))
    }

    /// What the exercise `id`'s sets can be measured in. Distance is for covering ground, so of
    /// the built-ins only a run, a walk, a ride, or a row offers it (the maintainer's call,
    /// 2026-12-23);
    /// one someone created can have any.
    public func measures(for id: Exercise.ID?) -> [Measure] {
        guard let shipped = id.flatMap(Exercise.builtIn(id:)),
              shipped.settings.measure != .distance, shipped.course == .foot
        else { return Measure.allCases }
        return Measure.allCases.filter { $0 != .distance }
    }
}
