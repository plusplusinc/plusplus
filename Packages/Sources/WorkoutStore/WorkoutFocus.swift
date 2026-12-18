/// What a workout mostly works, worked out from its exercises' tags, so its name is honest
/// about it.
enum WorkoutFocus: Equatable {
    /// Mostly stretches, over one part of the body or several.
    case mobility(StretchRegion)
    /// One group does most of the work.
    case group(MuscleGroup)
    /// Two groups share it, in declaration order.
    case pair(MuscleGroup, MuscleGroup)
    /// Upper body, two in three of it pushing.
    case push
    /// Upper body, two in three of it pulling.
    case pull
    /// Upper body, pushing and pulling about evenly.
    case upperBody
    case upperBodyAndCore
    case fullBody

    enum StretchRegion: CaseIterable {
        case lowerBody
        case upperBody
        case back
        case wholeBody
    }

    private static let upper: Set<MuscleGroup> = [.chest, .back, .shoulders, .arms]

    /// Stretches as a clear majority (seven in ten) is mobility. Otherwise the rest, the work,
    /// is named for the group that does three in five of it; else its two groups, unless both
    /// are upper body; else the parts of the body it spans, which is then the upper body at
    /// least, since legs and core on their own are a pair. Upper body alone is a push or a pull
    /// when two in three of it is, so push-ups and an overhead press are a push day.
    init(of exercises: [Exercise]) {
        let work = exercises.filter { !$0.isStretch }
        guard !work.isEmpty, (exercises.count - work.count) * 10 < exercises.count * 7 else {
            self = .mobility(Self.region(of: exercises.filter(\.isStretch)))
            return
        }
        // An exercise with several groups (one someone created) counts once in each.
        let counts = Dictionary(work.flatMap(\.muscleGroups).map { ($0, 1) }, uniquingKeysWith: +)
        let groups = MuscleGroup.allCases.filter { counts[$0] != nil }
        // Only one group can do three in five unless an exercise counts in several; then two
        // that both do are equal, and neither is the focus.
        let mains = groups.filter { (counts[$0] ?? 0) * 5 >= work.count * 3 }
        if mains.count == 1 {
            self = .group(mains[0])
        } else if groups.count == 2, !Self.upper.isSuperset(of: groups) {
            self = .pair(groups[0], groups[1])
        } else if counts[.legs] != nil {
            self = .fullBody
        } else if counts[.core] != nil {
            self = .upperBodyAndCore
        } else {
            self = Self.upperBody(work)
        }
    }

    private static func upperBody(_ exercises: [Exercise]) -> Self {
        let pushes = exercises.count { $0.tags.movement == .push }
        let pulls = exercises.count { $0.tags.movement == .pull }
        // Raises and hangs are neither, and on their own are no push day.
        guard pushes + pulls > 0 else { return .upperBody }
        if pushes * 3 >= (pushes + pulls) * 2 {
            return .push
        }
        if pulls * 3 >= (pushes + pulls) * 2 {
            return .pull
        }
        return .upperBody
    }

    /// The part of the body two in three of the stretches are for, else the whole body.
    private static func region(of stretches: [Exercise]) -> StretchRegion {
        let regions = stretches.map(\.stretchRegion)
        return StretchRegion.allCases.first { region in
            regions.count { $0 == region } * 3 >= regions.count * 2
        } ?? .wholeBody
    }

    /// The name, kept honest: one that mentions a group or muscle the workout doesn't work gives
    /// way to the muscle-group name, or its day for one group. A stretch counts only in a
    /// mobility workout: a chest stretch after back and legs work doesn't make it a chest
    /// workout.
    func checked(_ name: String, against exercises: [Exercise]) -> String {
        let words = Set(name.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init))
        let worked = if case .mobility = self {
            exercises
        } else {
            exercises.filter { !$0.isStretch }
        }
        let groups = Set(worked.flatMap(\.muscleGroups))
        let muscles = Set(worked.flatMap(\.tags.primary))
        let mentioned = MuscleGroup.allCases.filter { !words.isDisjoint(with: $0.words) }
        let honest = mentioned.allSatisfy(groups.contains)
            && ExerciseTags.Muscle.words.allSatisfy { word, claimed in
                !words.contains(word) || !muscles.isDisjoint(with: claimed)
            }
        guard honest else {
            if groups.count == 1, let only = groups.first {
                return only.dayName
            }
            return MuscleGroup.workoutName(for: groups) ?? name
        }
        return name
    }
}

extension Exercise {
    /// Where a stretch is felt, from the muscles it works first, or, for one known only by its
    /// groups (one someone created), from those; the whole body with neither.
    fileprivate var stretchRegion: WorkoutFocus.StretchRegion {
        let regions = tags.primary.isEmpty
            ? muscleGroups.map(\.region) : tags.primary.map(\.region)
        guard !regions.isEmpty else { return .wholeBody }
        return WorkoutFocus.StretchRegion.allCases.max { first, second in
            regions.count { $0 == first } < regions.count { $0 == second }
        } ?? .wholeBody
    }
}

extension MuscleGroup {
    fileprivate var region: WorkoutFocus.StretchRegion {
        switch self {
        case .chest, .shoulders, .arms: .upperBody
        case .back, .core: .back
        case .legs: .lowerBody
        }
    }
}

extension ExerciseTags.Muscle {
    fileprivate var region: WorkoutFocus.StretchRegion {
        switch self {
        case .chest, .frontDelts, .sideDelts, .rearDelts, .biceps, .triceps, .forearms: .upperBody
        case .lats, .upperBack, .lowerBack, .abs, .obliques: .back
        case .hipFlexors, .glutes, .quads, .hamstrings, .calves: .lowerBody
        }
    }

    /// The finer words a name may use, and the muscles that make each one honest.
    fileprivate static let words: [String: Set<Self>] = [
        "biceps": [.biceps],
        "triceps": [.triceps],
        "grip": [.forearms],
        "forearms": [.forearms],
        "glutes": [.glutes],
        "hamstrings": [.hamstrings],
        "hips": [.glutes, .hipFlexors, .hamstrings],
        "hip": [.glutes, .hipFlexors, .hamstrings],
        "calves": [.calves],
        "obliques": [.obliques],
    ]
}

extension MuscleGroup {
    /// The words a name uses for the group.
    fileprivate var words: Set<String> {
        switch self {
        case .chest: ["chest"]
        case .back: ["back"]
        case .shoulders: ["shoulder", "shoulders"]
        case .arms: ["arm", "arms"]
        case .legs: ["leg", "legs"]
        case .core: ["core", "abs"]
        }
    }

    /// "Leg day", "Core day".
    var dayName: String {
        switch self {
        case .chest: "Chest day"
        case .back: "Back day"
        case .shoulders: "Shoulder day"
        case .arms: "Arm day"
        case .legs: "Leg day"
        case .core: "Core day"
        }
    }
}
