#if os(iOS)
import SwiftUI

/// The SF Symbol each place goes by, the same in the drawer and in a workout's menu.
public enum PlaceSymbol: String {
    case workout = "checklist"
    case routine = "calendar"
    case log = "book.closed"
}

/// A workout's menu, on the workout's day and a finished one's (`BarDay`). Its heading is what it
/// opens on (Dave, 2026-12-31): "Next", with when that is and how long the workout takes, or "Not
/// scheduled" with how long; or "Log", the day, and how long it took. It is a row that only closes
/// the menu: the system draws a section's title gray whatever color it is
/// given, and a disabled row dimmed. Its rows are what it can do from there: Add to routine, for a
/// workout in no subroutine, or, with several subroutines, a submenu of them by name; then, apart,
/// the other places it has: from a log, the workout, with when it is up next; Routine, with the
/// names of the subroutines it is in; and Logs, a submenu of the other times it was done, the
/// newest first, left out while there are none. A place is its name alone, no verb and no arrow,
/// since the system marks only a row that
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

    /// The screen it opens on, with what the heading says of it.
    public enum Showing {
        /// The workout, and how long it takes, "45 min"; nil with no exercises.
        case workout(length: String?)
        case log(Log)
    }

    private let showing: Showing
    private let next: WorkoutRow.Next
    private let subroutines: [String]
    private let logs: [Log]
    private let adding: Adding?
    private let openWorkout: () -> Void
    private let openRoutine: () -> Void
    private let openLog: (Log.ID) -> Void

    public init(
        showing: Showing = .workout(length: nil),
        next: WorkoutRow.Next,
        subroutines: [String] = [],
        logs: [Log] = [],
        adding: Adding? = nil,
        openWorkout: @escaping () -> Void = { },
        openRoutine: @escaping () -> Void = { },
        openLog: @escaping (Log.ID) -> Void = { _ in },
    ) {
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

    /// What it opens on, and on a second line what goes with it, set apart by space.
    var heading: (title: String, detail: String?) {
        switch showing {
        case let .workout(length):
            switch next {
            // A day that says next itself, "Next Wednesday, 6 PM", is the title.
            case let .coming(day) where day.hasPrefix("Next "): (day, Self.detail([length]))
            case .up, .coming: ("Next", Self.detail([next.words, length]))
            case .notScheduled, .doneToday: (next.words, Self.detail([length]))
            }
        case let .log(log):
            ("Log", Self.detail([log.day, log.length]))
        }
    }

    private static func detail(_ parts: [String?]) -> String? {
        SpacedParts.text(parts.compactMap(\.self), stacked: false)
    }

    public var body: some View {
        // The system draws the line between two sections.
        Section {
            let heading = heading
            Button { } label: {
                Text(heading.title)
                if let detail = heading.detail {
                    Text(detail)
                }
            }
        }
        if let adding {
            Section { addRow(adding) }
        }
        Section { places }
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
        if case .log = showing {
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
        if !logs.isEmpty {
            Menu("Logs", systemImage: PlaceSymbol.log.rawValue) {
                ForEach(logs) { log in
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
        WorkoutMenu(
            showing: .workout(length: "45 min"),
            next: .coming("Thursday"),
            subroutines: ["Main"],
            logs: [
                .init(id: UUID(), day: "Mon, Dec 28", length: "42 min"),
                .init(id: UUID(), day: "Mon, Dec 21", length: "45 min"),
            ],
        )
    }
}
#endif
