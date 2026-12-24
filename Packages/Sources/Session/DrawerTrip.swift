/// A trip to a place by way of the drawer (`AppSession.show(_:after:throughDrawer:markWait:)`),
/// Done's to Log after a finish among them, as one sequence on the session's clock, one step at a
/// time: a lead, as a finish's "++" and the rest after it; then the drawer open, its mark moving
/// to the place, then closing over it. The session holds one only while it is under way. The app
/// reads the step, never a flag of its own: through the lead the screen holds still, no touch
/// reaching the app and the drawer locked (`AppSession.isHeldStill`). The workout a finish leaves
/// for Log to bring in is no part of the trip: it waits beside it, and after it
/// (`AppSession.justFinished`). A finish's "++" and rest are a lead alone, onto the screen after
/// a workout with no drawer (`AppSession.showFinished(after:)`).
///
/// What comes meanwhile, at each step:
/// - ++ or an edge swipe: refused through the lead; the drawer is open after it.
/// - A tap beside the drawer, a swipe closing it, or the app leaving the front: through the lead
///   and the drawer, the trip lands on its place at once, closed (`AppSession.closeDrawer()`).
/// - Workouts, or any other place shown: the trip ends there, and a finish's workout is left
///   for Log only where the app shows Log (`AppSession.endTrip(showing:)`): kept, a Log days
///   later left it out of its list, then brought it in.
/// - Back off a pushed workout: the pop goes ahead, and the trip still lands on its place;
///   through the lead no touch reaches the app to ask.
struct DrawerTrip {
    /// Where the trip goes.
    let place: AppSession.Showing
    var step: Step
    /// The trip's beats, one task on the session's clock; nil only as the trip starts.
    var beats: Task<Void, Never>?

    enum Step: CaseIterable {
        /// Before the drawer opens, as a finish's "++" and the rest after it: held still.
        case lead
        /// The drawer opening, or open already, its mark moving to the place, then closing over
        /// it.
        case drawer
    }
}
