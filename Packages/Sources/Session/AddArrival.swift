import Foundation
import WorkoutStore

/// An added exercise's way onto the workout screen, one step at a time: Add exercise's sheet
/// going down, the scroll to the list's end, the rest before the row shows, its entry, and,
/// after a Create, the hold before its own sheet rises; nil in `AppSession.addArrival` once
/// done. The screen plays the beats on their deadlines (`WorkoutScreen.add(_:created:)`,
/// `RailArrival.play`) and moves the step along (`AppSession.arrive(_:at:)`); what a tap does
/// at each step is `response(to:in:)`'s table, which the hold's end reads for whatever is
/// under way then (`AppSession.openCreatedSheet(_:after:isIdle:)`).
public struct AddArrival: Identifiable, Equatable, Sendable {
    /// This add's own identity: a later add of the same exercise is another arrival.
    public let id: UUID
    public let row: WorkoutExercise.ID
    /// After a Create, the row's sheet waiting for the hold's end; nil for a pick.
    public let created: Created?
    public internal(set) var step = Step.pickerGoing

    init(row: WorkoutExercise.ID, created: Created?) {
        id = UUID()
        self.row = row
        self.created = created
    }

    /// A created row's sheet: whether the workout was idle at the Create, read before the store
    /// took it, so a Start pressed since keeps the sheet down; and whether Customize opens with
    /// its name to type over, as after a Create with nothing typed.
    public struct Created: Equatable, Sendable {
        public let wasIdle: Bool
        public let needsName: Bool

        public init(wasIdle: Bool, needsName: Bool) {
            self.wasIdle = wasIdle
            self.needsName = needsName
        }
    }

    public enum Step: CaseIterable, Sendable {
        /// Add exercise's sheet going down, the row's place taken at the rail's end.
        case pickerGoing
        /// The list scrolling to its end, where the row will show.
        case reachingEnd
        /// The list at rest at its end, before the row shows (`addPause`).
        case resting
        /// The row entering, taking no taps until it has landed.
        case entering
        /// A created row landed, its sheet waiting out `createdHold`.
        case held
    }

    /// What can come while an add is under way.
    public enum Tap: CaseIterable, Sendable {
        /// Start pressed.
        case start
        /// ++ tapped, or an edge swipe under way: the drawer asked for.
        case drawer
        /// Back, or a back swipe, off a workout pushed on Workouts or Week.
        case back
        /// Another exercise picked or created.
        case add
        /// The + tapped, Add exercise's sheet up again.
        case addExercise
        /// Another row tapped, its sheet up.
        case row
    }

    public enum Response: Sendable {
        /// The arrival goes on as if nothing came.
        case carriesOn
        /// The row enters where the list is, with no scroll to the end: the end is then Start's
        /// room under the list (`WorkoutScreen.reachEnd(added:arrival:)`).
        case entersWhereItIs
        /// The row enters with the later add's row, which takes over the beats, and a created
        /// row's sheet never rises.
        case entersWithLaterAdd
        /// The created row's sheet stays down: the tap came first.
        case keepsSheetDown
        /// The arrival ends with its screen, whose task plays it.
        case endsWithScreen
    }

    /// What `tap` does to an add at `step`. Each held entry is read at the hold's end, so what
    /// came earlier and is still under way then, a drawer open or a later add still entering,
    /// keeps a created row's sheet down too.
    public static func response(to tap: Tap, in step: Step) -> Response {
        switch (tap, step) {
        case (.back, _): .endsWithScreen
        case (_, .held): .keepsSheetDown
        case (.start, .pickerGoing), (.start, .reachingEnd): .entersWhereItIs
        case (.add, .pickerGoing), (.add, .reachingEnd), (.add, .resting): .entersWithLaterAdd
        default: .carriesOn
        }
    }

    /// Whether a created row's sheet rises at the hold's end, with `taps` under way then.
    func sheetRises(under taps: Set<Tap>) -> Bool {
        created != nil && step == .held
            && taps.allSatisfy { Self.response(to: $0, in: step) == .carriesOn }
    }
}

extension AppSession {
    /// Starts an add of `row`, which takes over from any add still under way.
    public func beginAdd(of row: WorkoutExercise.ID, created: AddArrival.Created?) -> AddArrival {
        let arrival = AddArrival(row: row, created: created)
        addArrival = arrival
        return arrival
    }

    /// Whether `arrival` is still the add under way: a later add takes its place.
    public func isArriving(_ arrival: AddArrival) -> Bool {
        addArrival?.id == arrival.id
    }

    /// Moves `arrival` on to `step`, unless a later add has taken its place.
    public func arrive(_ arrival: AddArrival, at step: AddArrival.Step) {
        guard isArriving(arrival) else { return }
        addArrival?.step = step
    }

    /// Ends `arrival`, done, unless a later add has taken its place.
    public func endArrival(_ arrival: AddArrival) {
        guard isArriving(arrival) else { return }
        addArrival = nil
    }

    /// After a Create, once `hold` has passed, opens the landed row's sheet on Customize, as a
    /// tap on the row brings it, unless the table's held step says something under way keeps
    /// it down (`AddArrival.response(to:in:)`): Start pressed since an idle Create (`isIdle()`
    /// false), the drawer open or held, the app off this screen or workout, a later add, Add
    /// exercise's sheet, or another row's. That table is this path's whole guard, the drawer's
    /// included. Nothing opens if the wait is cancelled, as when the screen that asked goes and
    /// its task with it, or if the row has gone (`canOpenSheet(of:)`). The arrival ends here.
    public func openCreatedSheet(
        _ arrival: AddArrival,
        after hold: Duration,
        isIdle: () -> Bool,
    ) async {
        guard let created = arrival.created else { return }
        var isStarted = false
        let end = await holdEnd(after: hold) { isStarted = created.wasIdle && !isIdle() }
        guard end != .cancelled else { return }
        defer { endArrival(arrival) }
        var taps = Set<AddArrival.Tap>()
        if isStarted { taps.insert(.start) }
        if isDrawerOpen || isDrawerHeld { taps.insert(.drawer) }
        if end == .left { taps.insert(.back) }
        if !isArriving(arrival) { taps.insert(.add) }
        if addExercise != nil { taps.insert(.addExercise) }
        if rowSheet != nil { taps.insert(.row) }
        // Called once the row has landed, so the hold is the step, whatever took its place.
        var held = arrival
        held.step = .held
        guard held.sheetRises(under: taps), canOpenSheet(of: arrival.row) else { return }
        rowSheet = RowSheet(id: arrival.row, opensCustomizing: true, namesIt: created.needsName)
    }
}
