import DesignSystem
import Session
import SwiftUI
import WorkoutStore

// What a muscle group's screen and an exercise's share.

/// A workout pushed over `page`: opened or made from it, back returning there.
struct GroupWorkoutPush: ViewModifier {
    let page: AppSession.GroupPage
    let session: AppSession
    let namer: WorkoutNamer
    @Binding var finishBeats: FinishBeats
    /// End asked on the workout, whose dialog Log shows outside the stack.
    @Binding var pushedEnd: EndChoices?

    func body(content: Content) -> some View {
        content.navigationDestination(isPresented: isPushed) {
            OpenWorkoutScreen(
                session: session,
                namer: namer,
                finishBeats: $finishBeats,
                pushedEnd: $pushedEnd,
            )
        }
    }

    private var isPushed: Binding<Bool> {
        Binding {
            session.screen == .groupWorkout(page)
        } set: { isPushed in
            if !isPushed {
                session.popWorkout()
            }
        }
    }
}

/// The line at the top, "3 sets · Last trained 16 days ago", its count purple once there is one.
struct SetsSummary: View {
    let text: String
    let sets: Int

    @Environment(\.locale) private var locale

    var body: some View {
        Text(attributed)
            .font(.ppRowDetail)
            .foregroundStyle(.pp(.textSecondary))
    }

    private var attributed: AttributedString {
        var line = AttributedString.monoNumbers(text, font: .ppRowDetailNumber)
        if sets > 0, let range = line.range(of: sets.localized(locale)) {
            line[range].foregroundColor = .pp(.done)
        }
        return line
    }
}

/// A card's title, over it. Only seen: the card says its own name to VoiceOver.
struct CardTitle: View {
    private let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.ppRowTitle)
            .foregroundStyle(.pp(.textPrimary))
            .accessibilityHidden(true)
            .padding(.top, Spacing.xl)
            .padding(.bottom, Spacing.sm)
    }
}

/// A green + row in a card, for a button's or a menu's label.
struct CreateRow: View {
    let title: String

    var body: some View {
        CreateLabel(title: title, detail: nil)
            .padding(.vertical, Spacing.sm)
            .frame(maxWidth: .infinity, minHeight: Touch.minimum, alignment: .leading)
            .contentShape(.rect)
            .accessibilityElement(children: .combine)
    }
}

/// A green + row that offers `workouts` by name in the system's menu.
struct AddToWorkoutMenu: View {
    let title: String
    let workouts: [Workout]
    let namer: WorkoutNamer
    let onPick: (Workout.ID) -> Void

    var body: some View {
        Menu {
            Section("Add to") {
                ForEach(workouts) { workout in
                    Button(namer.listedName(of: workout)) { onPick(workout.id) }
                }
            }
        } label: {
            CreateRow(title: title)
        }
        .menuOrder(.fixed)
        .buttonStyle(.plain)
        .accessibilityIdentifier("group.add")
    }
}
