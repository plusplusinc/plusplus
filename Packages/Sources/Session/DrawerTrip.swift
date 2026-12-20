import Foundation
import WorkoutStore

/// A trip to a place by way of the drawer (`AppSession.show(_:after:throughDrawer:markWait:)`),
/// a finish's end to Log among them, as one sequence on the session's clock, one step at a
/// time: a lead, as a finish's "++" and the rest after it; the drawer open, its mark moving to
/// the place, then closing over it; and, after a finish, Log yet to bring the workout into
/// History. The app reads the step, never a flag of its own: through the lead the screen holds
/// still, no touch reaching the app and the drawer locked (`AppSession.isHeldStill`), and a
/// finish's workout is the one Log brings in (`AppSession.justFinished`).
///
/// What comes meanwhile, at each step:
/// - ++ or an edge swipe: refused through the lead; the drawer is open after it.
/// - A tap beside the drawer, a swipe closing it, or the app leaving the front: through the lead
///   and the drawer, the trip lands on its place at once, closed (`AppSession.closeDrawer()`).
/// - Workouts, or any other place shown: the trip ends there, and a finish's workout is left
///   for Log only where the app shows Log (`AppSession.endTrip(showing:)`): kept, a Log days
///   later left it out of History, then brought it in.
/// - Back off a pushed workout: refused through the lead, which holds the screen still; after
///   it, the pop goes ahead, and the trip still lands on its place.
public struct DrawerTrip {
    /// Where the trip goes.
    public let place: AppSession.Showing
    /// The workout a finish ended, which Log brings into History as it shows; nil for any other
    /// trip.
    public internal(set) var finished: WorkoutSession.ID?
    public internal(set) var step: Step
    /// The beats under way, one task on the session's clock; nil while Log is awaited.
    var beats: Task<Void, Never>?

    public enum Step: CaseIterable, Sendable {
        /// Before the drawer opens, as a finish's "++" and the rest after it: held still.
        case lead
        /// The drawer opening, or open already, its mark moving to the place, then closing over
        /// it.
        case drawer
        /// A finish's workout, Log yet to bring it into History: the trip has landed on Log, or
        /// none played, as with VoiceOver or a finish from the Watch.
        case awaitingLog
    }

    /// Whether the drawer's beats are still to play: through the lead or the drawer.
    var isUnderWay: Bool {
        step != .awaitingLog
    }
}
