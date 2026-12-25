@testable import WorkoutStore

extension PlanFixture {
    /// The built-ins there were when the plans' expected lines were written. Plans read against
    /// these alone, so a new built-in doesn't change what a plan here should come to.
    static let exercises = ExerciseList.builtIn.all.filter { ids.contains($0.id) }

    static let ids = Set("""
    backward-arm-circles balance-board-hold band-external-rotation band-internal-rotation
    band-pull-apart band-shoulder-dislocate barbell-back-squat barbell-bench-press
    barbell-deadlift barbell-overhead-press barbell-row biceps-curl bodyweight-squat
    bulgarian-split-squat burpee calf-raise calf-stretch cat-cow childs-pose chin-up
    cross-body-shoulder-stretch cycling dead-bug dead-hang decline-push-up
    doorway-chest-stretch dumbbell-bench-press dumbbell-row face-pull farmers-carry
    forward-arm-circles glute-bridge goblet-squat hammer-curl hamstring-stretch
    hanging-knee-raise inchworm incline-dumbbell-press incline-push-up incline-reverse-fly
    inverted-row jump-rope jumping-jacks kettlebell-swing kneeling-hip-flexor-stretch
    lateral-raise medicine-ball-toss mountain-climber overhead-press pallof-press
    pigeon-stretch plank pull-up push-up reverse-lunge ring-dip ring-push-up
    romanian-deadlift rowing running side-plank stationary-bike-ride step-up
    thoracic-rotation triceps-extension turkish-get-up waiter-carry walking-lunge
    worlds-greatest-stretch
    """.split(whereSeparator: \.isWhitespace).map(String.init))
}
