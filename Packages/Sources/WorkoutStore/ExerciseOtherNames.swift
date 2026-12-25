extension Exercise {
    /// What else people call a built-in, for search alone: never shown, stored, or taken, so
    /// someone can still create a "Shoulder press" of their own. A renamed or changed built-in
    /// keeps them. Empty for one someone created.
    ///
    /// Each is a whole name, since a search must find all its words in one. A plural, words in
    /// another order, or part of a name needs no entry: `ExerciseSearch` matches those. Nor does
    /// a name for another exercise, such as a leg raise for the hanging knee raise, or one that
    /// would crowd a common search, as "press-up" would put every push-up under "press".
    var otherNames: [String] {
        Self.otherNamesByID[id] ?? []
    }

    static let otherNamesByID: [String: [String]] = [
        // Chest
        "incline-push-up": ["Elevated push-up"],
        "decline-push-up": ["Feet-elevated push-up"],
        "dumbbell-bench-press": [
            "Dumbbell chest press", "Flat dumbbell press", "DB bench press",
        ],
        "incline-dumbbell-press": [
            "Incline dumbbell bench press", "Incline chest press", "Incline DB bench press",
        ],
        "barbell-bench-press": ["Flat bench press", "BB bench press"],
        "dumbbell-fly": ["Dumbbell chest fly", "Dumbbell flye", "DB fly"],
        "doorway-chest-stretch": ["Doorway pec stretch"],
        // Back
        "inverted-row": ["Bodyweight row", "Ring row"],
        "dumbbell-row": [
            "One-arm dumbbell row", "Single-arm dumbbell row", "Bent-over dumbbell row", "DB row",
        ],
        "barbell-row": ["Bent-over barbell row", "BB row"],
        "two-arm-dumbbell-row": ["Bent-over dumbbell row", "DB row"],
        "band-row": ["Resistance band row"],
        "band-lat-pulldown": ["Resistance band lat pull-down"],
        "dead-hang": ["Bar hang"],
        "farmers-carry": ["Farmer\u{2019}s walk", "Loaded carry"],
        "childs-pose": ["Balasana"],
        "cat-cow": ["Cat-camel"],
        "thoracic-rotation": ["T-spine rotation", "Open book"],
        // Shoulders
        "overhead-press": [
            "Dumbbell shoulder press", "Dumbbell overhead press", "Dumbbell military press",
            "DB shoulder press", "OHP",
        ],
        "barbell-overhead-press": [
            "Barbell shoulder press", "Standing military press", "Strict press", "OHP",
        ],
        "lateral-raise": ["Side raise", "Side lateral raise", "Lat raise"],
        "waiter-carry": ["Waiter\u{2019}s walk", "Overhead carry"],
        "incline-reverse-fly": ["Rear delt fly", "Rear delt raise", "Reverse flye"],
        "band-external-rotation": ["Shoulder external rotation", "Rotator cuff"],
        "band-internal-rotation": ["Shoulder internal rotation", "Rotator cuff"],
        "face-pull": ["Band face pull"],
        "backward-arm-circles": ["Reverse arm circles"],
        "cross-body-shoulder-stretch": ["Rear delt stretch"],
        "band-shoulder-dislocate": ["Shoulder pass-through"],
        // Arms
        "biceps-curl": ["Bicep curl", "Dumbbell curl", "DB curl"],
        "hammer-curl": ["Neutral-grip curl"],
        "triceps-extension": ["Overhead tricep extension", "Overhead triceps extension"],
        "skull-crusher": ["Lying dumbbell tricep extension", "Lying dumbbell triceps extension"],
        // Legs
        "dumbbell-goblet-squat": ["Dumbbell squat", "DB goblet squat"],
        "hip-thrust": ["Barbell hip thrust", "Barbell glute bridge"],
        "goblet-squat": ["Kettlebell squat", "KB squat"],
        "barbell-back-squat": ["BB squat"],
        "bulgarian-split-squat": ["Rear-foot-elevated split squat", "RFESS"],
        "step-up": ["Box step-up"],
        "calf-raise": ["Standing calf raise", "Heel raise"],
        "romanian-deadlift": [
            "Dumbbell RDL", "Dumbbell Romanian deadlift", "Stiff-leg deadlift", "Dumbbell deadlift",
        ],
        "barbell-deadlift": ["Conventional deadlift"],
        "kettlebell-swing": ["KB swing", "Russian swing"],
        "glute-bridge": ["Hip bridge"],
        "balance-board-hold": ["Wobble board"],
        "pigeon-stretch": ["Pigeon pose"],
        "walking-lunge": ["Dumbbell lunge"],
        "bodyweight-squat": ["Air squat"],
        "inchworm": ["Walkout"],
        "jump-rope": ["Skipping rope"],
        "stationary-bike-ride": ["Indoor cycling", "Exercise bike", "Spin bike"],
        "running": ["Run", "Jogging", "Treadmill"],
        "walking": ["Walk", "Treadmill walk"],
        "cycling": ["Bike ride", "Biking"],
        "rowing": ["Rowing machine", "Rower", "Erg"],
        // Core
        "crunch": ["Ab crunch"],
        "lying-leg-raise": ["Lying leg lift"],
        "plank": ["Front plank", "Forearm plank"],
        "side-plank": ["Side bridge"],
        "pallof-press": ["Paloff press", "Palloff press", "Anti-rotation press"],
        "turkish-get-up": ["TGU"],
        // Conditioning
        "medicine-ball-toss": ["Med ball throw", "Medicine ball throw"],
    ]
}
