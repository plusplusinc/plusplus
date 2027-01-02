import DesignSystem
import SwiftUI
import WorkoutStore

extension WorkoutScreen {
    /// Add exercise, a + floating above the key, which opens the picker.
    var addButton: some View {
        AddExerciseButton(titleEdit: $titleEdit, isNaming: namedSection != nil) { openPicker() }
    }

    /// Half up, however it opens, which puts Search within a thumb's reach; pulled up, it stays
    /// up until it closes. What is picked goes in `section`, or the last one.
    func openPicker(in section: WorkoutSection.ID? = nil) {
        closeHeartRate()
        pickerDetent = .medium
        session.openAddExercise(in: section)
    }

    /// A tap anywhere on an empty workout, or below the last row, and below its sections' cards
    /// with the button under them where it has any, opens the picker, once the
    /// keyboard is down if it is up or going down, so the two never cross: one that ended the
    /// title's edit opens it too, as it would with the keyboard down (`TapPastTitle`). Never in
    /// the key's bar, which is the key's even with no key in it, as through "Start in": a tap
    /// beside the low +, or where a key had just gone, opened the picker mid-workout.
    func tappedList(at location: CGPoint) {
        let isBelowRows = location.y >= listEnd.top && location.y < listEnd.barTop
        guard isBlank || isBelowRows else { return }
        tappedToAdd()
    }

    /// Opens the picker on a tap, for `section` or the last one, once the keyboard is down.
    func tappedToAdd(in section: WorkoutSection.ID? = nil) {
        tappedSection = section
        if titleTap.tap() {
            openPicker(in: section)
        }
    }

    /// Whether nothing is under the title: no exercise, and no section's card.
    var isBlank: Bool {
        workout.exercises.isEmpty && workout.sections.isEmpty
    }

    /// A touch outside the title ends its edit.
    func touchedDownOutsideTitle() {
        titleTap.touchDown(.outside)
        titleEdit.end()
    }

    /// After `delay`, once the sheet that changed the workout has gone, brings the screen's foot
    /// in line with the exercises, in one transaction for Start and the +: rising on the rising
    /// half of the key's swap, going down on its dropping half. Read when it runs, so an add or
    /// Remove meanwhile leaves it where the workout is by then. On a deadline from the pick or
    /// Remove, not the sheet's `onDismiss`, which came about 0.6 s after either, once the sheet
    /// had visibly gone (`exerciseSheetGone`).
    func settleFoot(after delay: Duration) {
        guard workout.exercises.isEmpty != footShowsEmpty else { return }
        guard delay > .zero else { return footFollowsExercises() }
        let start = ContinuousClock.now
        Task {
            try? await Task.sleep(until: start + delay, tolerance: .zero, clock: .continuous)
            footFollowsExercises()
        }
    }

    private func footFollowsExercises() {
        let isEmpty = workout.exercises.isEmpty
        guard isEmpty != footShowsEmpty else { return }
        withAnimation(isEmpty ? .keyDrop : .keyRise) {
            footShowsEmpty = isEmpty
        }
    }

    /// From Remove in the exercise sheet to the sheet having slid away, when Start and the + go
    /// down, so the drop is seen: the sheet's top cleared the screen's bottom 0.27 to 0.3 s after
    /// Remove, and at 0.5 s, or at the sheet's `onDismiss` (0.6 s), the foot then stood still for
    /// a beat before dropping.
    static let exerciseSheetGone: Duration = .milliseconds(370)
}

/// Where the room under the last row starts, and where the key's bar starts, in the window's
/// space. A class, unobserved, so following them as the list scrolls redraws nothing: only a tap
/// reads them.
final class ListEnd {
    var top: CGFloat = .infinity
    var barTop: CGFloat = .infinity

    /// The bar's top, measured on the list inside it: the list's bottom safe area is the bar's
    /// room and the home indicator's.
    nonisolated static func barTop(of proxy: GeometryProxy) -> CGFloat {
        proxy.frame(in: .global).maxY - proxy.safeAreaInsets.bottom
    }
}

/// Add exercise's +. While the keyboard is up, as the title or a section's name is edited, it fades
/// out, keeping its place. It reads the title's edit through a binding, so a focus change redraws
/// it and not the screen.
struct AddExerciseButton: View {
    @Binding var titleEdit: TitleEdit
    let isNaming: Bool
    let action: () -> Void

    var body: some View {
        let isTyping = titleEdit.isEditing || isNaming
        Button("Add exercise", systemImage: "plus", action: action)
            .opacity(isTyping ? 0 : 1)
            .allowsHitTesting(!isTyping)
            .accessibilityShown(!isTyping)
            .animation(.fade, value: isTyping)
    }
}
