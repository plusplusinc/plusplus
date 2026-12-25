// Other names for the built-ins. `same` is another way to say it; `likely` is a choice, since the
// words cover more than one exercise and this is the one they usually mean, so its row says so.
// Someone's own exercise of that name wins over a `same`, never over a `likely`, which only names
// nobody's exercise has. Keys go through `ExerciseNames.key(_:)`, so spelling and order are free.

extension ExerciseNames {
    static let same = keyed([
        "barbell-bench-press": ["bb bench", "barbell flat bench press", "barbell bench"],
        "dumbbell-bench-press": [
            "db bench", "db flat bench", "dumbbell chest press", "dumbbell floor bench",
        ],
        "incline-dumbbell-press": [
            "incline db bench press", "incline db bench", "db incline", "incline dumbbell chest press",
        ],
        "barbell-back-squat": [
            "back squat", "barbell squat", "high bar squat", "low bar squat", "high bar back squat",
            "low bar back squat",
        ],
        "bodyweight-squat": ["air squat", "bw squat", "prisoner squat"],
        "barbell-deadlift": ["bb deadlift", "dead", "conventional deadlift"],
        "barbell-overhead-press": [
            "barbell press", "barbell shoulder press", "military press", "barbell military press",
            "standing barbell press", "strict overhead press", "barbell strict press",
        ],
        "overhead-press": [
            "db shoulder press", "db overhead press", "db military press", "standing db press",
            "seated db press", "two dumbbell shoulder press",
        ],
        "barbell-row": [
            "bent over barbell row", "barbell bent row", "bent over bb row", "bb bent over row",
        ],
        "dumbbell-row": [
            "dumbbell bent over row", "bent over dumbbell row",
            "one arm row", "one arm dumbbell row", "one arm db row", "bench supported one arm row",
            "one arm bent over row", "one arm bent over dumbbell row",
        ],
        "inverted-row": ["ring row", "bodyweight row", "australian pull up", "trx row"],
        "push-up": ["press up", "full push up"],
        "biceps-curl": [
            "db curl", "dumbbell biceps curl", "standing dumbbell curl", "dumbbell curl",
            "alternating dumbbell curl", "alternate dumbbell curl",
        ],
        "lateral-raise": [
            "side lateral raise", "side raise", "dumbbell side raise", "db lat raise",
            "dumbbell lateral raise",
        ],
        "kettlebell-swing": ["kb swing", "russian kettlebell swing", "two hand kettlebell swing"],
        "bulgarian-split-squat": [
            "rear foot elevated split squat", "back foot elevated split squat", "rfess",
        ],
        "step-up": ["dumbbell step up", "box step up"],
        "calf-raise": ["standing calf raise", "dumbbell calf raise", "calf", "calve"],
        "plank": ["front plank", "forearm plank", "elbow plank", "plank hold"],
        "side-plank": ["side plank hold"],
        "farmers-carry": ["farmers walk", "dumbbell farmers carry", "dumbbell farmers walk"],
        "waiter-carry": ["waiter walk", "waiters carry", "waiters walk", "overhead carry"],
        "hanging-knee-raise": ["hanging knee tuck"],
        "pallof-press": ["band pallof press", "banded pallof press", "band anti rotation press"],
        "face-pull": ["band face pull", "banded face pull"],
        "band-pull-apart": ["pull apart", "banded pull apart"],
        "jumping-jacks": ["star jump"],
        "jump-rope": ["skip rope", "rope skipping", "jumping rope"],
        "stationary-bike-ride": ["stationary bike", "exercise bike", "spin bike", "assault bike"],
        "rowing": ["rowing machine", "rower", "row machine", "row erg", "erg", "indoor rower"],
        "running": ["run", "outdoor run"],
        "cycling": ["cycle", "bike ride", "outdoor ride"],
        "worlds-greatest-stretch": ["worlds greatest"],
        "childs-pose": ["child pose"],
        "cat-cow": ["cat camel", "cat cow stretch"],
        "turkish-get-up": ["get up", "kettlebell turkish get up", "kettlebell get up"],
        "burpee": ["burpees"],
        "dead-hang": ["bar hang", "passive hang"],
        "pigeon-stretch": ["pigeon pose", "pigeon"],
        "kneeling-hip-flexor-stretch": ["half kneeling hip flexor stretch"],
        "doorway-chest-stretch": ["doorway stretch", "doorway pec stretch"],
        "band-shoulder-dislocate": [
            "band dislocate", "shoulder dislocate", "band pass through",
        ],
        "thoracic-rotation": ["t spine rotation", "thoracic spine rotation"],
        "medicine-ball-toss": ["med ball toss", "medicine ball throw"],
        "ring-dip": ["dip on rings"],
        "glute-bridge": ["hip bridge", "bodyweight glute bridge"],
        "walking-lunge": ["dumbbell walking lunge"],
        "reverse-lunge": ["dumbbell reverse lunge", "backward lunge"],
        "goblet-squat": ["kettlebell goblet squat"],
        "cross-body-shoulder-stretch": ["cross body stretch"],
    ])

    static let likely = keyed([
        "barbell-bench-press": ["bench press", "bench", "flat bench", "flat bench press"],
        "dumbbell-bench-press": ["db press"],
        "barbell-back-squat": ["squat"],
        "barbell-deadlift": ["deadlift"],
        "barbell-overhead-press": [
            "overhead press", "press", "strict press", "standing press", "standing overhead press",
        ],
        "overhead-press": ["shoulder press", "seated shoulder press", "arnold press"],
        "incline-dumbbell-press": ["incline press", "incline bench", "incline bench press"],
        "barbell-row": ["row", "bent over row", "bent row", "pendlay row"],
        "biceps-curl": ["curl", "biceps"],
        "triceps-extension": [
            "overhead triceps extension", "overhead dumbbell triceps extension",
            "dumbbell overhead triceps extension", "triceps",
            "one dumbbell overhead triceps extension",
        ],
        "ring-dip": ["dip", "chest dip", "parallel bar dip", "weighted dip"],
        "walking-lunge": ["lunge", "dumbbell lunge", "forward lunge"],
        "bulgarian-split-squat": ["split squat", "bulgarian squat", "bulgarian", "dumbbell split squat"],
        "kettlebell-swing": ["swing"],
        "goblet-squat": ["dumbbell goblet squat", "goblet", "goblet box squat"],
        "farmers-carry": [
            "farmers", "kettlebell farmers carry", "kettlebell farmers walk", "carry",
            "loaded carry",
        ],
        "waiter-carry": ["kettlebell waiter carry", "kettlebell overhead carry"],
        "incline-reverse-fly": [
            "reverse fly", "rear delt fly", "dumbbell reverse fly", "dumbbell rear delt fly",
            "bent over reverse fly", "bent over rear delt fly", "rear delt raise",
            "bent over lateral raise",
        ],
        "hanging-knee-raise": ["knee raise"],
        "running": ["jog", "treadmill", "treadmill run", "jog run", "run jog"],
        "stationary-bike-ride": ["bike", "spin", "airdyne", "air bike"],
        "rowing": ["row intervals"],
        "forward-arm-circles": ["arm circle", "arm circles"],
        "kneeling-hip-flexor-stretch": ["hip flexor stretch"],
        "cross-body-shoulder-stretch": ["shoulder stretch"],
        "doorway-chest-stretch": ["chest stretch", "pec stretch"],
        "thoracic-rotation": ["open book", "open books"],
        "medicine-ball-toss": ["wall ball"],
        "pigeon-stretch": ["glute stretch"],
        "band-external-rotation": ["external rotation"],
        "band-internal-rotation": ["internal rotation"],
        "dead-hang": ["hang"],
        "balance-board-hold": ["balance board"],
    ])

    /// The exercise done with dumbbells for one done with a bar, by id: what a weight lighter
    /// than an empty bar, or one in each hand, says it is.
    static let dumbbellTwin = [
        "barbell-bench-press": "dumbbell-bench-press",
        "barbell-overhead-press": "overhead-press",
        "barbell-row": "dumbbell-row",
        "barbell-deadlift": "romanian-deadlift",
    ]

    private static func keyed(_ names: [String: [String]]) -> [String: String] {
        let pairs = names.flatMap { id, others in others.map { (key($0), id) } }
        return Dictionary(pairs, uniquingKeysWith: { first, _ in first })
    }
}
