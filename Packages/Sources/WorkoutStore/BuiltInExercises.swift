extension Exercise {
    /// The exercises that come with the app, A to Z.
    ///
    /// Grouped here by muscle group, for reading only. A name is plain when there is one common
    /// version; a variant carries its implement in the name, as its own exercise. Tags read
    /// movement, then primary muscles, then secondary ones, then kind when it isn't strength.
    /// Each has only the plan parts that apply to it, set by hand rather than read from its
    /// equipment: its measure and default sets, reps, or time, what it holds, and whether it is
    /// done per side.
    public static let builtIn: [Self] = (upperBody + legsAndCore)
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }

    /// Built-ins the app no longer offers, as they shipped. A row stores its exercise's id and
    /// numbers, not whether it is per side, so a built-in whose numbers would change meaning is
    /// kept here for the rows that have it, and a new one offered under its own id.
    static let retired: [Self] = [
        // Per side, though its sides alternate: `walking-lunge-alternating` took its place.
        Self(
            id: "walking-lunge",
            name: "Walking lunge",
            muscleGroups: [.legs],
            equipment: [.dumbbells],
            plan: .init(sets: 3, target: .reps(10)),
            load: .pair,
            startsAt: StartingWeight(pounds: 20, kilograms: 8),
            perSide: true,
            tags: .init(.lunge, [.quads, .glutes], [.hamstrings]),
        ),
    ]

    /// The built-in exercise with this id, as a stored row names it, one no longer offered too.
    public static func builtIn(id: String) -> Self? {
        builtInByID[id]
    }

    private static let builtInByID = Dictionary(uniqueKeysWithValues: (builtIn + retired).map { (
        $0.id,
        $0,
    ) })

    private static let upperBody: [Self] = [
        // Chest
        Self(
            id: "push-up",
            name: "Push-up",
            muscleGroups: [.chest],
            plan: .init(sets: 3, target: .reps(10)),
            tags: .init(.push, [.chest, .triceps], [.frontDelts, .abs]),
        ),
        Self(
            id: "ring-push-up",
            name: "Ring push-up",
            muscleGroups: [.chest],
            equipment: [.rings],
            plan: .init(sets: 3, target: .reps(10)),
            tags: .init(.push, [.chest, .triceps], [.frontDelts, .abs]),
        ),
        Self(
            id: "incline-push-up",
            name: "Incline push-up",
            muscleGroups: [.chest],
            equipment: [.bench],
            plan: .init(sets: 3, target: .reps(10)),
            tags: .init(.push, [.chest, .triceps], [.frontDelts, .abs]),
        ),
        Self(
            id: "decline-push-up",
            name: "Decline push-up",
            muscleGroups: [.chest],
            equipment: [.bench],
            plan: .init(sets: 3, target: .reps(10)),
            tags: .init(.push, [.chest, .frontDelts], [.triceps, .abs]),
        ),
        Self(
            id: "dumbbell-bench-press",
            name: "Dumbbell bench press",
            muscleGroups: [.chest],
            equipment: [.dumbbells, .bench],
            plan: .init(sets: 3, target: .reps(10)),
            load: .pair,
            startsAt: StartingWeight(pounds: 25, kilograms: 10),
            tags: .init(.push, [.chest], [.triceps, .frontDelts]),
        ),
        Self(
            id: "incline-dumbbell-press",
            name: "Incline dumbbell press",
            muscleGroups: [.chest],
            equipment: [.dumbbells, .bench],
            plan: .init(sets: 3, target: .reps(10)),
            load: .pair,
            startsAt: StartingWeight(pounds: 20, kilograms: 8),
            tags: .init(.push, [.chest, .frontDelts], [.triceps]),
        ),
        Self(
            id: "barbell-bench-press",
            name: "Barbell bench press",
            muscleGroups: [.chest],
            equipment: [.barbell, .bench],
            plan: .init(sets: 3, target: .reps(5)),
            load: .bar,
            tags: .init(.push, [.chest], [.triceps, .frontDelts]),
        ),
        Self(
            id: "ring-dip",
            name: "Ring dip",
            muscleGroups: [.chest],
            equipment: [.rings],
            plan: .init(sets: 3, target: .reps(8)),
            tags: .init(.push, [.chest, .triceps], [.frontDelts], nearMax: true),
        ),
        Self(
            id: "doorway-chest-stretch",
            name: "Doorway chest stretch",
            muscleGroups: [.chest],
            plan: .init(sets: 1, target: .time(seconds: 60)),
            tags: .init(nil, [.chest], [.frontDelts], .stretch),
        ),
        // Back
        Self(
            id: "pull-up",
            name: "Pull-up",
            muscleGroups: [.back],
            equipment: [.pullUpBar],
            plan: .init(sets: 3, target: .reps(6)),
            tags: .init(.pull, [.lats], [.biceps, .upperBack, .forearms], nearMax: true),
        ),
        Self(
            id: "chin-up",
            name: "Chin-up",
            muscleGroups: [.back],
            equipment: [.pullUpBar],
            plan: .init(sets: 3, target: .reps(6)),
            tags: .init(.pull, [.lats, .biceps], [.upperBack, .forearms], nearMax: true),
        ),
        Self(
            id: "inverted-row",
            name: "Inverted row",
            muscleGroups: [.back],
            equipment: [.rings],
            plan: .init(sets: 3, target: .reps(10)),
            tags: .init(.pull, [.upperBack, .lats], [.biceps, .rearDelts]),
        ),
        Self(
            id: "dumbbell-row",
            name: "Dumbbell row",
            muscleGroups: [.back],
            equipment: [.dumbbells, .bench],
            plan: .init(sets: 3, target: .reps(10)),
            load: .single,
            startsAt: StartingWeight(pounds: 25, kilograms: 12),
            perSide: true,
            tags: .init(.pull, [.lats, .upperBack], [.biceps, .rearDelts]),
        ),
        Self(
            id: "barbell-row",
            name: "Barbell row",
            muscleGroups: [.back],
            equipment: [.barbell],
            plan: .init(sets: 3, target: .reps(8)),
            load: .bar,
            tags: .init(.pull, [.upperBack, .lats], [.biceps, .rearDelts, .lowerBack]),
        ),
        Self(
            id: "dead-hang",
            name: "Dead hang",
            muscleGroups: [.back],
            equipment: [.pullUpBar],
            plan: .init(sets: 3, target: .time(seconds: 30)),
            tags: .init(.hold, [.forearms, .lats], [.upperBack]),
        ),
        // Back, as Dead hang is: the forearms grip, and the upper back is the other muscle it
        // mostly works (decided 2026-12-23).
        Self(
            id: "farmers-carry",
            name: "Farmer\u{2019}s carry",
            muscleGroups: [.back],
            equipment: [.dumbbells],
            plan: .init(sets: 3, target: .time(seconds: 30)),
            load: .pair,
            startsAt: StartingWeight(pounds: 25, kilograms: 12),
            tags: .init(.carry, [.forearms, .upperBack], [.abs, .obliques]),
        ),
        Self(
            id: "childs-pose",
            name: "Child\u{2019}s pose",
            muscleGroups: [.back],
            plan: .init(sets: 1, target: .time(seconds: 60)),
            tags: .init(nil, [.lats, .lowerBack], [.glutes], .stretch),
        ),
        Self(
            id: "cat-cow",
            name: "Cat-cow",
            muscleGroups: [.back],
            plan: .init(sets: 1, target: .reps(10)),
            tags: .init(nil, [.lowerBack, .upperBack], [.abs], .stretch),
        ),
        Self(
            id: "thoracic-rotation",
            name: "Thoracic rotation",
            muscleGroups: [.back],
            plan: .init(sets: 1, target: .reps(10)),
            perSide: true,
            tags: .init(.rotation, [.upperBack], [.obliques], .stretch),
        ),
        // Shoulders
        Self(
            id: "overhead-press",
            name: "Overhead press",
            muscleGroups: [.shoulders],
            equipment: [.dumbbells],
            plan: .init(sets: 3, target: .reps(10)),
            load: .pair,
            startsAt: StartingWeight(pounds: 15, kilograms: 6),
            tags: .init(.push, [.frontDelts, .sideDelts], [.triceps]),
        ),
        Self(
            id: "barbell-overhead-press",
            name: "Barbell overhead press",
            muscleGroups: [.shoulders],
            equipment: [.barbell],
            plan: .init(sets: 3, target: .reps(5)),
            load: .bar,
            tags: .init(.push, [.frontDelts, .sideDelts], [.triceps, .upperBack]),
        ),
        Self(
            id: "lateral-raise",
            name: "Lateral raise",
            muscleGroups: [.shoulders],
            equipment: [.dumbbells],
            plan: .init(sets: 3, target: .reps(12)),
            load: .pair,
            startsAt: StartingWeight(pounds: 10, kilograms: 4),
            tags: .init(nil, [.sideDelts]),
        ),
        Self(
            id: "waiter-carry",
            name: "Waiter carry",
            muscleGroups: [.shoulders],
            equipment: [.dumbbells],
            plan: .init(sets: 3, target: .time(seconds: 30)),
            load: .single,
            startsAt: StartingWeight(pounds: 10, kilograms: 4),
            perSide: true,
            tags: .init(.carry, [.frontDelts, .sideDelts, .upperBack], [.triceps, .abs, .obliques]),
        ),
        Self(
            id: "face-pull",
            name: "Face pull",
            muscleGroups: [.shoulders],
            equipment: [.band],
            plan: .init(sets: 3, target: .reps(15)),
            tags: .init(.pull, [.rearDelts, .upperBack], singleJoint: true),
        ),
        Self(
            id: "incline-reverse-fly",
            name: "Incline reverse fly",
            muscleGroups: [.shoulders],
            equipment: [.dumbbells, .bench],
            plan: .init(sets: 3, target: .reps(12)),
            load: .pair,
            startsAt: StartingWeight(pounds: 10, kilograms: 4),
            tags: .init(.pull, [.rearDelts], [.upperBack], singleJoint: true),
        ),
        Self(
            id: "band-external-rotation",
            name: "Band external rotation",
            muscleGroups: [.shoulders],
            equipment: [.band],
            plan: .init(sets: 2, target: .reps(15)),
            perSide: true,
            tags: .init(nil, [.rearDelts], [.upperBack]),
        ),
        Self(
            id: "band-internal-rotation",
            name: "Band internal rotation",
            muscleGroups: [.shoulders],
            equipment: [.band],
            plan: .init(sets: 2, target: .reps(15)),
            perSide: true,
            tags: .init(nil, [.frontDelts], [.chest]),
        ),
        Self(
            id: "forward-arm-circles",
            name: "Forward arm circles",
            muscleGroups: [.shoulders],
            plan: .init(sets: 1, target: .time(seconds: 30)),
            tags: .init(nil, [.sideDelts, .frontDelts], [.rearDelts], .stretch),
        ),
        Self(
            id: "backward-arm-circles",
            name: "Backward arm circles",
            muscleGroups: [.shoulders],
            plan: .init(sets: 1, target: .time(seconds: 30)),
            tags: .init(nil, [.sideDelts, .rearDelts], [.frontDelts], .stretch),
        ),
        Self(
            id: "band-pull-apart",
            name: "Band pull-apart",
            muscleGroups: [.shoulders],
            equipment: [.band],
            plan: .init(sets: 3, target: .reps(15)),
            tags: .init(.pull, [.rearDelts, .upperBack], singleJoint: true),
        ),
        Self(
            id: "cross-body-shoulder-stretch",
            name: "Cross-body shoulder stretch",
            muscleGroups: [.shoulders],
            plan: .init(sets: 1, target: .time(seconds: 30)),
            perSide: true,
            tags: .init(nil, [.rearDelts], [.upperBack], .stretch),
        ),
        Self(
            id: "band-shoulder-dislocate",
            name: "Band shoulder dislocate",
            muscleGroups: [.shoulders],
            equipment: [.band],
            plan: .init(sets: 1, target: .reps(10)),
            tags: .init(nil, [.frontDelts, .chest], [.upperBack], .stretch),
        ),
        // Arms
        Self(
            id: "biceps-curl",
            name: "Biceps curl",
            muscleGroups: [.arms],
            equipment: [.dumbbells],
            plan: .init(sets: 3, target: .reps(12)),
            load: .pair,
            startsAt: StartingWeight(pounds: 15, kilograms: 6),
            tags: .init(.pull, [.biceps], [.forearms], singleJoint: true),
        ),
        Self(
            id: "hammer-curl",
            name: "Hammer curl",
            muscleGroups: [.arms],
            equipment: [.dumbbells],
            plan: .init(sets: 3, target: .reps(12)),
            load: .pair,
            startsAt: StartingWeight(pounds: 15, kilograms: 6),
            tags: .init(.pull, [.biceps, .forearms], singleJoint: true),
        ),
        Self(
            id: "triceps-extension",
            name: "Triceps extension",
            muscleGroups: [.arms],
            equipment: [.dumbbells],
            plan: .init(sets: 3, target: .reps(12)),
            load: .single,
            startsAt: StartingWeight(pounds: 20, kilograms: 8),
            tags: .init(.push, [.triceps], singleJoint: true),
        ),
    ]
}
