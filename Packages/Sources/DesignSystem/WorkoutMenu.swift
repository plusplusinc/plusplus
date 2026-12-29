#if os(iOS)
import SwiftUI

/// The SF Symbol each place goes by, the same in the drawer and in a workout's menu.
public enum PlaceSymbol: String {
    case workout = "checklist"
    case routine = "calendar"
    case log = "book.closed"
}

/// A workout's menu, the same rows wherever it opens (Dave, 2026-12-29), under the workout's name
/// (`NextMenu`) and under a finished one's (`FinishedDay`): Add to routine, for a workout not in
/// the routine's order; then, apart, the places it has: the workout, saying when it is up next,
/// Routine, and Logs, a submenu of the times it was done, the newest first, left out while there
/// are none. The place `showing` has the system's checkmark, and a tap on it only closes the
/// menu. A place is its name alone, no verb and no arrow, since the system marks only a row that
/// opens a submenu.
public struct WorkoutMenu: View {
    /// A time through the workout: its day, "Mon, Dec 28", and under it its length, "42 min".
    public struct Log: Identifiable {
        public let id: UUID
        let day: String
        let length: String

        public init(id: UUID, day: String, length: String) {
            self.id = id
            self.day = day
            self.length = length
        }
    }

    /// The screen it opens on.
    public enum Showing: Equatable {
        case workout
        case log(Log.ID)
    }

    private let showing: Showing
    private let next: WorkoutRow.Next
    private let logs: [Log]
    private let addToRoutine: (() -> Void)?
    private let openWorkout: () -> Void
    private let openRoutine: () -> Void
    private let openLog: (Log.ID) -> Void

    public init(
        showing: Showing = .workout,
        next: WorkoutRow.Next,
        logs: [Log] = [],
        addToRoutine: (() -> Void)? = nil,
        openWorkout: @escaping () -> Void = { },
        openRoutine: @escaping () -> Void = { },
        openLog: @escaping (Log.ID) -> Void = { _ in },
    ) {
        self.showing = showing
        self.next = next
        self.logs = logs
        self.addToRoutine = addToRoutine
        self.openWorkout = openWorkout
        self.openRoutine = openRoutine
        self.openLog = openLog
    }

    /// When the workout is up next, under "Workout": "Next: Thursday, 6:00 PM". A colon, since
    /// "Next Thursday" is a week further on, and none before a day that already says next.
    static func line(for next: WorkoutRow.Next) -> String {
        switch next {
        case let .up(words), let .coming(words):
            words.hasPrefix("Next ") ? words : "Next: \(words)"
        case .notScheduled, .doneToday: next.words
        }
    }

    public var body: some View {
        if let addToRoutine {
            Button("Add to routine", systemImage: "calendar.badge.plus", action: addToRoutine)
            Divider()
        }
        PlaceButton(isShowing: showing == .workout, action: openWorkout) {
            Text("Workout")
            Text(Self.line(for: next))
            Image(systemName: PlaceSymbol.workout.rawValue)
        }
        Button("Routine", systemImage: PlaceSymbol.routine.rawValue, action: openRoutine)
        if !logs.isEmpty {
            Menu("Logs", systemImage: PlaceSymbol.log.rawValue) {
                ForEach(logs) { log in
                    PlaceButton(isShowing: showing == .log(log.id)) {
                        openLog(log.id)
                    } label: {
                        Text(log.day)
                        Text(log.length)
                    }
                }
            }
        }
    }
}

/// A menu's row that goes to a place, or, for the one showing, has the system's checkmark, which
/// a menu draws for a `Toggle`.
private struct PlaceButton<Label: View>: View {
    let isShowing: Bool
    let action: () -> Void
    @ViewBuilder let label: Label

    var body: some View {
        if isShowing {
            Toggle(isOn: .constant(true)) { label }
        } else {
            Button(action: action) { label }
        }
    }
}

#Preview {
    Menu("Open") {
        WorkoutMenu(next: .coming("Thursday"), logs: [
            .init(id: UUID(), day: "Mon, Dec 28", length: "42 min"),
            .init(id: UUID(), day: "Mon, Dec 21", length: "45 min"),
        ])
    }
}
#endif
