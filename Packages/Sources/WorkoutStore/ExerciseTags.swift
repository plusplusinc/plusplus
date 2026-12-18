/// What an exercise does, in a small fixed vocabulary, finer than its muscle group, so a workout
/// can be named for what it is. Internal words: a name never uses them as they are ("hinge").
struct ExerciseTags: Equatable, Sendable {
    /// Nil for a stretch, and for anything none of the patterns fits (a calf raise).
    let movement: Movement?
    /// What the exercise mostly works.
    let primary: Set<Muscle>
    /// What it works along the way.
    let secondary: Set<Muscle>
    let kind: Kind
    /// Moves one joint (a curl, a fly, a pull-apart), so it rests like an isolation lift, while
    /// its movement still names Push and Pull days.
    let singleJoint: Bool
    /// Bodyweight near most people's max (a pull-up, a dip), so it rests as a loaded lift does,
    /// not a step shorter.
    let nearMax: Bool

    init(
        _ movement: Movement?,
        _ primary: Set<Muscle>,
        _ secondary: Set<Muscle> = [],
        _ kind: Kind = .strength,
        singleJoint: Bool = false,
        nearMax: Bool = false,
    ) {
        self.movement = movement
        self.primary = primary
        self.secondary = secondary
        self.kind = kind
        self.singleJoint = singleJoint
        self.nearMax = nearMax
    }

    enum Movement: Sendable {
        case push
        case pull
        case squat
        case hinge
        case lunge
        case carry
        case rotation
        case hold
    }

    enum Muscle: Sendable {
        case chest
        case lats
        case upperBack
        case frontDelts
        case sideDelts
        case rearDelts
        case biceps
        case triceps
        case forearms
        case abs
        case obliques
        case lowerBack
        case hipFlexors
        case glutes
        case quads
        case hamstrings
        case calves
    }

    enum Kind: Sendable {
        case strength
        /// A stretch or mobility drill.
        case stretch
        case balance
        /// Work for the heart and lungs as much as the muscles.
        case conditioning
    }
}

extension ExerciseTags {
    /// These tags as an exercise of `kind` has them, everything else kept.
    func with(_ kind: Kind) -> Self {
        Self(
            movement,
            primary,
            secondary,
            kind,
            singleJoint: singleJoint,
            nearMax: nearMax,
        )
    }
}

extension Exercise {
    /// A stretch or mobility drill rather than strength work, so a workout of them is named for
    /// what it is.
    var isStretch: Bool {
        tags.kind == .stretch
    }
}
