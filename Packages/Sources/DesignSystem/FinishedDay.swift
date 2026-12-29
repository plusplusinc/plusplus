#if os(iOS)
import SwiftUI

/// What a finished workout's title says under its name, the day it was, in a purple capsule where
/// the workout screen has its own (`NextMenu`), and as that one, a button opening the system's
/// menu: one item goes to the workout, and says under it when that is up next, then Routine and
/// the workout's other Logs (`PlacesMenu`). With no
/// `next`, its workout deleted, it is the day alone: no chevron, and VoiceOver reads it as text.
/// As the page turns into the workout, it becomes that screen's button where it is (`turnsTo`).
public struct FinishedDay: View {
    private let day: String
    private let spoken: String
    private let next: WorkoutRow.Next?
    private let turnsTo: WorkoutRow.Next?
    private let logs: [LogsMenu.Log]
    private let openLog: (LogsMenu.Log.ID) -> Void
    private let openRoutine: () -> Void
    private let action: () -> Void

    public init(
        day: String,
        spoken: String,
        next: WorkoutRow.Next? = nil,
        turnsTo: WorkoutRow.Next? = nil,
        logs: [LogsMenu.Log] = [],
        openLog: @escaping (LogsMenu.Log.ID) -> Void = { _ in },
        openRoutine: @escaping () -> Void = { },
        action: @escaping () -> Void = { },
    ) {
        self.openRoutine = openRoutine
        self.logs = logs
        self.openLog = openLog
        self.day = day
        self.spoken = spoken
        self.next = next
        self.turnsTo = turnsTo
        self.action = action
    }

    private var face: DayCapsule.Face {
        turnsTo.map(DayCapsule.Face.init) ?? DayCapsule.Face(done: day)
    }

    /// When the workout is up next, under the menu's "Workout": "Next: Thursday, 6:00 PM".
    /// A colon, since "Next Thursday" is a week further on, and none before a day that already
    /// says next.
    static func line(for next: WorkoutRow.Next) -> String {
        switch next {
        case let .up(words), let .coming(words):
            words.hasPrefix("Next ") ? words : "Next: \(words)"
        case .notScheduled, .doneToday: next.words
        }
    }

    public var body: some View {
        if let next {
            Menu {
                PlaceButton(
                    "Workout",
                    symbol: .workout,
                    line: Self.line(for: next),
                    action: action,
                )
                .accessibilityIdentifier("finished.toWorkout")
                PlacesMenu(openRoutine: openRoutine, logs: logs, openLog: openLog)
            } label: {
                DayCapsule(face: face)
                    .padding(NextMenu.touchOutset)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            // The touch room, given back to the layout.
            .padding(NextMenu.touchOutset.negated)
            // A menu reads as a pop-up button, which says it opens one.
            .accessibilityLabel(spoken)
            .accessibilityIdentifier("finished.day")
        } else {
            DayCapsule(face: face, opensMenu: false)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken)
        }
    }
}

#Preview {
    VStack(alignment: .leading, spacing: Spacing.md) {
        FinishedDay(day: "Thu, Dec 24", spoken: "", next: .coming("Thursday, 6:00 PM"))
        FinishedDay(day: "Thu, Dec 24", spoken: "", next: .notScheduled)
        FinishedDay(day: "Thu, Dec 24", spoken: "")
    }
    .padding()
    .background(Color.pp(.background))
}
#endif
