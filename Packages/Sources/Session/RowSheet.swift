import Foundation
import WorkoutStore

/// A row's open sheet: which row, and whether it opens on Customize, as after Create. The flag
/// rides with the sheet's item: a separate state set with it read as unset in the sheet.
public struct RowSheet: Identifiable {
    public let id: WorkoutExercise.ID
    public var opensCustomizing: Bool
    /// Whether it opens on the list to swap the exercise from.
    public var opensSwapping: Bool
    /// Whether Customize opens with the name selected to type over, as after a Create with
    /// nothing typed.
    public var namesIt: Bool
    /// This opening's own identity, which the sheet's content takes, so every opening starts
    /// from fresh state. A sheet asked for while the last one was still going down came up with
    /// the last one's state: on the form its Customize had pushed, the last exercise's name in
    /// it (measured on iOS 27, with the system's sheet slowed).
    public let opening = UUID()
    /// A set of the row, opened on its own sheet from the current exercise's line or figures;
    /// nil for the exercise's sheet. One value, so a set's sheet and the exercise's are never up
    /// together, and every guard that keeps a row's sheet apart from the drawer holds for both.
    public var set: SetOpening?
    /// A set opened on its own sheet over this one, from the sets in it.
    public internal(set) var setOver: SetOpening?
    /// Whether the exercise's sheet opens at full height with its note being written, as a tap
    /// on the note does.
    public var editsNote: Bool

    public init(
        id: WorkoutExercise.ID,
        opensCustomizing: Bool = false,
        opensSwapping: Bool = false,
        namesIt: Bool = false,
        set: SetOpening? = nil,
        editsNote: Bool = false,
    ) {
        self.id = id
        self.opensCustomizing = opensCustomizing
        self.opensSwapping = opensSwapping
        self.namesIt = namesIt
        self.set = set
        self.editsNote = editsNote
    }
}

/// A set opened on its own sheet, and the part it opens on: a tap on the reps opens Reps, on
/// the weight Weight, on its label the first row its sheet has.
///
/// It holds the workout's own set, which stays the same one while a set the Watch logged late
/// moves where it is shown (`AppSession.set(of:)`): a shown one held by an open sheet named
/// another set from then on, and a step changed that.
public struct SetOpening: Equatable, Identifiable, Sendable {
    public let id = UUID()
    let set: PlannedSet
    /// The exercise it was as it opened.
    let exerciseID: Exercise.ID?
    public let part: PlanPart

    /// The same set on the same part, whichever tap opened it.
    public static func == (one: Self, other: Self) -> Bool {
        one.set == other.set && one.exerciseID == other.exerciseID && one.part == other.part
    }
}

extension AppSession {
    /// Waits out `hold` and says whether the app is still on the screen and workout it was on:
    /// false if the wait was cancelled, as when the screen that waits goes and its task with it.
    func stays(after hold: Duration) async -> Bool {
        await holdEnd(after: hold) == .stayed
    }

    /// Waits out `hold` and says how it ended: cancelled, or with the app still on the screen
    /// and workout it was on, or off them. A workout popped off the Workouts screen goes some
    /// 0.3 s after the pop, so its screen's task can outlive the pop: a sheet set in between,
    /// with nothing to show it, kept the drawer shut on the Workouts screen. `read` runs at the
    /// hold's end, before where the app is is compared, so a change it makes counts.
    func holdEnd(after hold: Duration, reading read: () -> Void = { }) async -> HoldEnd {
        let screen = screen
        let workout = current.id
        // A sleep that had already ended when it was cancelled resumes without throwing.
        guard await (try? Task.sleep(for: hold, tolerance: .zero)) != nil, !Task.isCancelled
        else { return .cancelled }
        read()
        return self.screen == screen && current.id == workout ? .stayed : .left
    }

    enum HoldEnd {
        case cancelled
        case stayed
        case left
    }
}
