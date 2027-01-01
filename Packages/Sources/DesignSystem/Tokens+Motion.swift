import SwiftUI

/// The app's motions, as durations in seconds, for a deadline timed to one
/// (`.seconds(Motion.fade)`)
/// or a spring that takes the same length. Each has an `Animation` of the same name below; reach
/// for that, and name a duration beside its feature only for that feature's own choreography
/// (`SetMotion`, `KeyTravel`, `RailEntry`).
public nonisolated enum Motion {
    public static let keyStrike: TimeInterval = 0.06
    public static let quickChange: TimeInterval = 0.15
    public static let nudge: TimeInterval = 0.2
    public static let railChange: TimeInterval = 0.25
    public static let tapChange: TimeInterval = railChange
    public static let scroll: TimeInterval = 0.35
    public static let roll: TimeInterval = 0.45
    public static let rearrange: TimeInterval = 0.5
    public static let fade: TimeInterval = 0.2
}

nonisolated extension Animation {
    /// The primary key going down onto its ledge and back as it is struck. Reduce Motion keeps
    /// it: a 4 pt press, not a move.
    public static let keyStrike = Animation.easeOut(duration: Motion.keyStrike)

    /// Something small changing where it is: a key back up from a press, a value's digits
    /// rolling, a time's piece arriving, the pause icon turning, a deleted row fading as the
    /// rows below close its gap. Reduce Motion keeps it, as a fade where the site crossfades.
    public static let quickChange = Animation.snappy(duration: Motion.quickChange)

    /// A move that keeps up with a finger on the rail: rows stepping aside, a held card lifting
    /// and settling, the room above the rail, a node let go, a held row's loop heads hiding.
    /// With Reduce Motion, rows go at once and strokes use `.fade`.
    public static let nudge = Animation.snappy(duration: Motion.nudge)

    /// A row going onto or off a rail, and what it moves; a cancelled drag's card going back:
    /// quicker than `.snappy`'s default, which let the rows below a deleted one drift up. With
    /// Reduce Motion, each site goes at once or uses `.fade`.
    public static let railChange = Animation.snappy(duration: Motion.railChange)

    /// A control opening, closing, or sliding in answer to a tap, as a search field out of its
    /// button, a value row, or the ruler: as quick as a row onto a rail, since `.snappy`'s
    /// default read sluggish there too. With Reduce Motion, the search field and filters use
    /// `.fade` and the ruler jumps; check `accessibilityReduceMotion` at a new site.
    public static let tapChange = railChange

    /// The list scrolling itself somewhere: to the top at Start, to the end for an added row,
    /// back to the current exercise; and Routine's list opening an added row's place. With
    /// Reduce Motion, the list jumps.
    public static let scroll = Animation.snappy(duration: Motion.scroll)

    /// A text turning to a new reading, as a counter does: a number's changing characters
    /// (`rollsCharacters(on:)`), as the set's number and a rest's seconds, and words whole
    /// (`rollsWords(on:)`), as a Routine row's day. Under a second, so one second's
    /// roll ends before the next starts. With Reduce Motion, a crossfade on `.fade`.
    public static let roll = Animation.snappy(duration: Motion.roll)

    /// A whole list taking a new order at once, each row going straight to its place: Routine's
    /// rows as Shuffle turns on or off. Eased in and out, so rows passing each other read as one
    /// unhurried move. With Reduce Motion, the new order crossfades in on `.fade`.
    public static let rearrange = Animation.timingCurve(0.45, 0, 0.2, 1, duration: Motion.rearrange)

    /// Something fading in or out while nothing near it moves (a bar item, a button, a line),
    /// and Reduce Motion's stand-in for a move: a card, a row, the drawer, or a control fading
    /// where it would have moved. Reduce Motion keeps it.
    public static let fade = Animation.easeOut(duration: Motion.fade)

    /// The two halves of a fade through (`AnyTransition.fadeThrough`): what goes, and what takes
    /// its place once it has gone.
    public static let fadeOut = Animation.easeOut(duration: Motion.fade / 2)
    public static let fadeAfterOut = Animation.fade.delay(Motion.fade / 2)
}

extension AnyTransition {
    /// One thing taking another's place: the first is gone before the next comes, as a pill's
    /// words, and, with Reduce Motion, a page. A crossfade shows both, and where they have much
    /// the same words in much the same places, as a workout and its log do, the words print over
    /// each other.
    public static let fadeThrough = AnyTransition.asymmetric(
        insertion: .opacity.animation(.fadeAfterOut),
        removal: .opacity.animation(.fadeOut),
    )
}

/// The app's haptics, named by the moment they mark. They play with Reduce Motion on too: none
/// is gated on it.
nonisolated extension SensoryFeedback {
    /// A choice made or a value stepped: an appearance, a length, a checklist item, a chip, a
    /// value's step or ruler tick.
    public static let picked = SensoryFeedback.selection

    /// Something switched on or off, as Routine's days: what the system's switch (`UISwitch`,
    /// SwiftUI's `Toggle`) plays on iPhone, whose feedback generator is a light impact.
    public static let switched = SensoryFeedback.impact(weight: .light)

    /// A held row's gap reaching a new slot: a step up from `.selection`, which was too faint to
    /// feel mid-set, and unlike the lift's light impact. Not `.alignment`: on iPhone it plays
    /// nothing, as it is canvas feedback, for Apple Pencil Pro on iPad.
    public static let slotPassed = SensoryFeedback.impact(flexibility: .rigid, intensity: 0.6)

    /// A row lifted, dropped, or landing in the list.
    public static let rowPlaced = SensoryFeedback.impact(weight: .light)

    /// One side of a set logged.
    public static let sideLogged = SensoryFeedback.impact(weight: .light)

    /// The workout reaching its next beat on its own: a move landing on the next node, "Start
    /// in" running into the set. A tick lighter than a log's.
    public static let reached = SensoryFeedback.impact(weight: .light, intensity: 0.6)

    /// Something made: a set logged, the workout started, a superset paired (firmer than a
    /// slot's tick), a finish's first beat.
    public static let made = SensoryFeedback.impact(weight: .medium)

    /// An end felt with the phone set down: a rest or a timed set run out; a finish's second
    /// beat.
    public static let ended = SensoryFeedback.impact(weight: .heavy)

    /// The drawer starting to open: solid, between soft (muddy) and rigid, and lighter than
    /// shutting.
    public static let drawerOpened = SensoryFeedback.impact(flexibility: .solid, intensity: 0.5)

    /// The drawer starting to shut: solid, as opening is, and firmer, so it's felt as the drawer
    /// closes.
    public static let drawerClosed = SensoryFeedback.impact(flexibility: .solid, intensity: 0.7)
}
