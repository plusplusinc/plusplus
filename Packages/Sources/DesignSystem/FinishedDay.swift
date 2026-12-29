#if os(iOS)
import SwiftUI

/// What a finished workout's title says under its name, the day it was, in a purple capsule where
/// the workout screen has its own (`NextMenu`), and as that one, a button opening the system's
/// menu, with the same rows (`WorkoutMenu`). With no
/// `menu`, its workout deleted, it is the day alone: no chevron, and VoiceOver reads it as text.
/// As the page turns into the workout, it becomes that screen's button where it is (`turnsTo`).
public struct FinishedDay: View {
    private let day: String
    private let spoken: String
    private let turnsTo: WorkoutRow.Next?
    private let menu: WorkoutMenu?

    public init(
        day: String,
        spoken: String,
        turnsTo: WorkoutRow.Next? = nil,
        menu: WorkoutMenu? = nil,
    ) {
        self.day = day
        self.spoken = spoken
        self.turnsTo = turnsTo
        self.menu = menu
    }

    private var face: DayCapsule.Face {
        turnsTo.map(DayCapsule.Face.init) ?? DayCapsule.Face(done: day)
    }

    public var body: some View {
        if let menu {
            Menu {
                menu
            } label: {
                DayCapsule(face: face)
                    .padding(.horizontal, Spacing.sm)
                    .frame(height: Touch.minimum)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            // The touch room at its sides, given back to the layout.
            .padding(.horizontal, -Spacing.sm)
            // A menu reads as a pop-up button, which says it opens one.
            .accessibilityLabel(spoken)
            .accessibilityIdentifier(turnsTo == nil ? "finished.day" : "workout.next")
        } else {
            DayCapsule(face: face, opensMenu: false)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken)
        }
    }
}

#Preview {
    VStack(alignment: .leading, spacing: Spacing.md) {
        FinishedDay(day: "Thu, Dec 24", spoken: "", menu: WorkoutMenu(next: .notScheduled))
        FinishedDay(day: "Thu, Dec 24", spoken: "")
    }
    .padding()
    .background(Color.pp(.background))
}
#endif
