#if os(iOS)
import SwiftUI

/// The SF Symbol each place goes by, the same in the drawer and in a workout's menu.
public enum PlaceSymbol: String {
    case workout = "checklist"
    case routine = "calendar"
    case log = "book.closed"
}

/// A workout's menu, on the workout's day and a finished one's (`BarDay`). Its heading, the
/// system's, is the place it opens on and what goes with it (Dave, 2026-12-31): "Workout", when it
/// is up next, and how long it takes; or "Log", the day, and how long it took. The heading and not
/// a dimmed row, which read as one switched off. Its rows are what it can do from there: Add to
/// routine, for a workout the routine doesn't have, or, with several subroutines, a submenu of
/// those that don't, by name, left out once all do; then, apart, the other places it has: from a
/// log, the workout, with when it is up next; Routine, with the names of the subroutines it is in;
/// and Logs, a submenu of the other times it was done, the newest first, left out while there are
/// none. A place is its name alone, no verb and no arrow, since the system marks only a row that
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

    /// A subroutine that Add to routine can put the workout in.
    public struct Subroutine: Identifiable {
        public let id: UUID
        let name: String

        public init(id: UUID, name: String) {
            self.id = id
            self.name = name
        }
    }

    /// What Add to routine offers.
    public enum Adding {
        /// To the routine's only subroutine, at a tap.
        case toRoutine(() -> Void)
        /// To one of several, by its id.
        case toOne(of: [Subroutine], (Subroutine.ID) -> Void)
    }

    /// The screen it opens on.
    public enum Showing: Equatable {
        case workout
        case log(Log.ID)
    }

    private let length: String?
    private let showing: Showing
    private let next: WorkoutRow.Next
    private let subroutines: [String]
    private let logs: [Log]
    private let adding: Adding?
    private let openWorkout: () -> Void
    private let openRoutine: () -> Void
    private let openLog: (Log.ID) -> Void

    public init(
        length: String? = nil,
        showing: Showing = .workout,
        next: WorkoutRow.Next,
        subroutines: [String] = [],
        logs: [Log] = [],
        adding: Adding? = nil,
        openWorkout: @escaping () -> Void = { },
        openRoutine: @escaping () -> Void = { },
        openLog: @escaping (Log.ID) -> Void = { _ in },
    ) {
        self.length = length
        self.showing = showing
        self.next = next
        self.subroutines = subroutines
        self.logs = logs
        self.adding = adding
        self.openWorkout = openWorkout
        self.openRoutine = openRoutine
        self.openLog = openLog
    }

    private static let addSymbol = "calendar.badge.plus"

    /// The place it opens on, and on a second line what goes with it, set apart by space.
    var heading: (place: String, detail: String) {
        switch showing {
        case .workout:
            ("Workout", Self.detail([next.words, length]))
        case let .log(id):
            ("Log", Self.detail(logs.first { $0.id == id }.map { [$0.day, $0.length] } ?? []))
        }
    }

    private static func detail(_ parts: [String?]) -> String {
        SpacedParts.text(parts.compactMap(\.self), stacked: false) ?? ""
    }

    /// The times it was done but the one showing.
    var otherLogs: [Log] {
        logs.filter { showing != .log($0.id) }
    }

    public var body: some View {
        // The system draws the line between two sections, and a section's title over its rows.
        if let adding {
            Section(heading.place + "\n" + heading.detail) { addRow(adding) }
            Section { places }
        } else {
            Section(heading.place + "\n" + heading.detail) { places }
        }
    }

    @ViewBuilder private func addRow(_ adding: Adding) -> some View {
        switch adding {
        case let .toRoutine(add):
            Button("Add to routine", systemImage: Self.addSymbol, action: add)
        case let .toOne(subroutines, add):
            Menu("Add to routine", systemImage: Self.addSymbol) {
                ForEach(subroutines) { subroutine in
                    Button(subroutine.name) { add(subroutine.id) }
                }
            }
        }
    }

    @ViewBuilder private var places: some View {
        if showing != .workout {
            Button(action: openWorkout) {
                Text("Workout")
                Text(next.words)
                Image(systemName: PlaceSymbol.workout.rawValue)
            }
        }
        Button(action: openRoutine) {
            Text("Routine")
            if !subroutines.isEmpty {
                Text(subroutines.joined(separator: ", "))
            }
            Image(systemName: PlaceSymbol.routine.rawValue)
        }
        if !otherLogs.isEmpty {
            Menu("Logs", systemImage: PlaceSymbol.log.rawValue) {
                ForEach(otherLogs) { log in
                    Button { openLog(log.id) } label: {
                        Text(log.day)
                        Text(log.length)
                    }
                }
            }
        }
    }
}

#Preview {
    Menu("Open") {
        WorkoutMenu(length: "45 min", next: .coming("Thursday"), subroutines: ["Main"], logs: [
            .init(id: UUID(), day: "Mon, Dec 28", length: "42 min"),
            .init(id: UUID(), day: "Mon, Dec 21", length: "45 min"),
        ])
    }
}
#endif
