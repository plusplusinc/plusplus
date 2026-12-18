import Foundation
import WorkoutStore

/// A row's open sheet: which row, and whether it opens on Customize, as after Create. The flag
/// rides with the sheet's item: a separate state set with it read as unset in the sheet.
public struct RowSheet: Identifiable {
    public let id: WorkoutExercise.ID
    public var opensCustomizing: Bool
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
    /// Whether the exercise's sheet opens at full height with its note being written, as a tap
    /// on the note does.
    public var editsNote: Bool

    public init(
        id: WorkoutExercise.ID,
        opensCustomizing: Bool = false,
        namesIt: Bool = false,
        set: SetOpening? = nil,
        editsNote: Bool = false,
    ) {
        self.id = id
        self.opensCustomizing = opensCustomizing
        self.namesIt = namesIt
        self.set = set
        self.editsNote = editsNote
    }
}

/// A set opened on its own sheet, and the part it opens on: a tap on the reps opens Reps, on
/// the weight Weight, on its label the first row its sheet has.
public struct SetOpening: Equatable, Sendable {
    public var set: PlannedSet
    public var part: PlanPart

    public init(set: PlannedSet, part: PlanPart) {
        self.set = set
        self.part = part
    }
}

extension AppSession {
    /// Changes `set` to `numbers`: a logged set's numbers as done, or what the set whose turn it
    /// is will be logged at (`WorkoutAction.change`). The row's plan stays.
    public func change(_ set: PlannedSet, to numbers: SetNumbers, at now: Date = .now) {
        send(.did(.change(set, to: numbers)), at: now)
    }
}

extension AppSession {
    /// Opens `sheet` once `hold` has passed, as a created row's does, if `wanted()` still says so
    /// then. Nothing opens if the wait is cancelled, as when the screen that asked goes and its
    /// task with it, or the app has left that screen or workout meanwhile: a workout popped off
    /// the Workouts screen goes some 0.3 s after the pop, and a sheet set in between, with
    /// nothing to show it, kept the drawer shut on the Workouts screen.
    public func openRowSheet(
        _ sheet: RowSheet,
        after hold: Duration,
        if wanted: () -> Bool,
    ) async {
        guard await stays(after: hold, if: wanted) else { return }
        openRowSheet(sheet)
    }

    /// Waits out `hold` and says whether `wanted()` still holds and the app is still on the
    /// screen and workout it was on: false if the wait was cancelled, as when the screen that
    /// waits goes and its task with it. `wanted()` is read first, so a change it makes counts.
    func stays(after hold: Duration, if wanted: () -> Bool = { true }) async -> Bool {
        let screen = screen
        let workout = opened.id
        // A sleep that had already ended when it was cancelled resumes without throwing.
        guard await (try? Task.sleep(for: hold, tolerance: .zero)) != nil, !Task.isCancelled
        else { return false }
        return wanted() && self.screen == screen && opened.id == workout
    }
}
