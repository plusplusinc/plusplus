import Foundation
import WorkoutStore

/// An added exercise's way onto the workout screen, one step at a time: Add exercise's sheet
/// going down, the scroll to the list's end, the rest before the row shows, its entry, and,
/// after a Create, the hold before its own sheet rises. The screen plays the beats on their
/// deadlines (`WorkoutScreen.add(_:created:)`, `RailArrival.play`) and moves the step along
/// (`AppSession.arrive(_:at:)`). What a tap does at each step is `response(to:in:)`'s table,
/// read where the app decides: a later add at its own start, for each add still coming in
/// (`AppSession.beginAdd(of:created:)`); Start's room before the scroll to the end
/// (`AppSession.entersWhereItIs(_:isMakingRoom:)`); and the held column at the hold's end, for
/// whatever is under way then (`AppSession.openCreatedSheet(_:after:isIdle:)`).
public struct AddArrival: Identifiable, Equatable, Sendable {
    /// This add's own identity: a later add of the same exercise is another arrival.
    public let id: UUID
    public let row: WorkoutExercise.ID
    /// After a Create, the row's sheet waiting for the hold's end; nil for a pick.
    public let created: Created?
    /// Where the add is while it is still coming in; never `held`, which comes after.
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
        /// The picker gone and the list not at its end: the scroll there due, then under way.
        case reachingEnd
        /// The list at rest at its end, before the row shows (`addPause`).
        case resting
        /// The row entering, taking no taps until it has landed.
        case entering
        /// A created row landed, its sheet waiting out `createdHold`: it has come in.
        case held
    }

    /// What can come while an add is under way.
    public enum Tap: CaseIterable, Sendable {
        /// Start pressed: before the hold, its room under the list, out of sight, which a
        /// move's room counts as too (`WorkoutScreen.makeRoomBelow()`).
        case start
        /// ++ tapped, or an edge swipe under way: the drawer asked for.
        case drawer
        /// Back, or a back swipe, off a workout pushed on Workouts or Routine.
        case back
        /// Another exercise picked or created.
        case add
        /// The + tapped, Add exercise's sheet up again.
        case addExercise
        /// Another row tapped, its sheet up.
        case row
    }

    public enum Response: Sendable {
        /// The add goes on as if nothing came: a later add once this row is entering.
        case carriesOn
        /// The row enters where the list is, with no scroll to the end: the end is then Start's
        /// room under the list. Read once, as the scroll is due; pressed while the scroll runs,
        /// Start's room holds the list where it is (`WorkoutScreen.makeRoomBelow()`).
        case entersWhereItIs
        /// The row enters with the later add's row, which takes over the beats, and a created
        /// row's sheet never rises.
        case entersWithLaterAdd
        /// The created row's sheet stays down: the tap came first.
        case keepsSheetDown
    }

    /// What `tap` does to an add at `step`; nil where nothing in the app asks, since no beat
    /// there has a choice to make: the drawer, Back, and the sheets before the hold, and Start
    /// once the scroll to the end is past. Each held entry is read at the hold's end, so what
    /// came earlier and is still under way then, a drawer open or a later add still entering,
    /// keeps a created row's sheet down too.
    public static func response(to tap: Tap, in step: Step) -> Response? {
        switch (tap, step) {
        case (_, .held): .keepsSheetDown
        case (.start, .pickerGoing), (.start, .reachingEnd): .entersWhereItIs
        case (.add, .pickerGoing), (.add, .reachingEnd), (.add, .resting): .entersWithLaterAdd
        case (.add, .entering): .carriesOn
        default: nil
        }
    }

    /// Whether a created row's sheet rises at the hold's end, with `taps` under way then.
    static func sheetRises(under taps: Set<Tap>) -> Bool {
        taps.allSatisfy { response(to: $0, in: .held) != .keepsSheetDown }
    }
}

extension AppSession {
    /// Starts an add of `row`. Each add still coming in meets it as the table says at its step:
    /// one it takes over stops coming in, and one already entering carries on.
    public func beginAdd(of row: WorkoutExercise.ID, created: AddArrival.Created?) -> AddArrival {
        arrivals.removeAll { AddArrival.response(to: .add, in: $0.step) == .entersWithLaterAdd }
        let arrival = AddArrival(row: row, created: created)
        arrivals.append(arrival)
        return arrival
    }

    /// Whether `arrival` is still coming in: not landed, or taken over by a later add.
    public func isArriving(_ arrival: AddArrival) -> Bool {
        arrivals.contains { $0.id == arrival.id }
    }

    /// Moves `arrival` on to `step` while it is still coming in.
    public func arrive(_ arrival: AddArrival, at step: AddArrival.Step) {
        guard let index = arrivals.firstIndex(where: { $0.id == arrival.id }) else { return }
        arrivals[index].step = step
    }

    /// Ends `arrival`'s coming in, landed: a created row then waits out its hold on the
    /// screen's task (`openCreatedSheet(_:after:isIdle:)`).
    public func endArrival(_ arrival: AddArrival) {
        arrivals.removeAll { $0.id == arrival.id }
    }

    /// Whether `arrival`'s row enters where the list is, with Start's room under the list
    /// (`isMakingRoom`), as the table says at the step it is at. One taken over is asked only
    /// before its scroll, where the table answers alike for both steps.
    public func entersWhereItIs(_ arrival: AddArrival, isMakingRoom: Bool) -> Bool {
        guard isMakingRoom else { return false }
        guard let step = arrivals.first(where: { $0.id == arrival.id })?.step else { return true }
        return AddArrival.response(to: .start, in: step) == .entersWhereItIs
    }

    /// After a Create, once `hold` has passed, opens the landed row's sheet on Customize, as a
    /// tap on the row brings it, unless the table's held step says something under way keeps
    /// it down (`AddArrival.response(to:in:)`): Start pressed since an idle Create (`isIdle()`
    /// false), the drawer open or held, the app off this screen or workout, a later add still
    /// coming in, Add exercise's sheet, another row's, or a row held or its menu open
    /// (`isRowHeld()`). A row that has gone keeps it down at
    /// the one door every row's sheet goes through (`openRowSheet(_:)`). Nothing opens if the
    /// wait is cancelled, as when the screen that asked goes and its task with it.
    public func openCreatedSheet(
        _ arrival: AddArrival,
        after hold: Duration,
        isIdle: () -> Bool,
        isRowHeld: () -> Bool = { false },
    ) async {
        guard let created = arrival.created else { return }
        var isStarted = false
        let end = await holdEnd(after: hold) { isStarted = created.wasIdle && !isIdle() }
        guard end != .cancelled else { return }
        var taps = Set<AddArrival.Tap>()
        if isStarted { taps.insert(.start) }
        if isDrawerOpen || isDrawerHeld { taps.insert(.drawer) }
        if end == .left { taps.insert(.back) }
        // A later pick stops coming in as it lands, and a later Create too.
        if !arrivals.isEmpty { taps.insert(.add) }
        if addExercise != nil { taps.insert(.addExercise) }
        if rowSheet != nil || isRowHeld() { taps.insert(.row) }
        guard AddArrival.sheetRises(under: taps) else { return }
        openRowSheet(RowSheet(id: arrival.row, opensCustomizing: true, namesIt: created.needsName))
    }
}
