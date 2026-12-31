import Session
import SwiftUI
import WorkoutStore

/// What a subroutine's menu on Routine asked for (`subroutineAlerts(_:session:onDelete:)`): which
/// one, and its name, for Rename to change and Delete to say. Both outlast the alert, which still
/// shows them as it goes.
struct SubroutineQuestion {
    private(set) var id: Subroutine.ID?
    var name = ""
    var isRenaming = false
    var isDeleting = false

    var isBlank: Bool {
        name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    mutating func rename(_ id: Subroutine.ID, named name: String) {
        self = Self(id: id, name: name, isRenaming: true)
    }

    mutating func delete(_ id: Subroutine.ID, named name: String) {
        self = Self(id: id, name: name, isDeleting: true)
    }
}

extension View {
    /// The two alerts of a subroutine's menu. "Rename subroutine" has its name in a field,
    /// selected, and Save is off while that is blank. "Delete <name>?" says what goes, its
    /// schedule, and what stays, its workouts; confirmed, it calls `onDelete`.
    func subroutineAlerts(
        _ question: Binding<SubroutineQuestion>,
        session: AppSession,
        onDelete: @escaping (Subroutine.ID) -> Void,
    ) -> some View {
        modifier(SubroutineAlerts(question: question, session: session, onDelete: onDelete))
    }
}

private struct SubroutineAlerts: ViewModifier {
    @Binding var question: SubroutineQuestion
    let session: AppSession
    let onDelete: (Subroutine.ID) -> Void

    func body(content: Content) -> some View {
        content
            .alert(
                "Rename subroutine",
                isPresented: $question.isRenaming,
                presenting: question.id,
            ) { id in
                TextField("Name", text: $question.name)
                Button("Cancel", role: .cancel) { }
                Button("Save") { session.rename(id, to: question.name) }
                    .disabled(question.isBlank)
            }
            // An alert's field is UIKit's and ignores a `TextSelection`: selected as it takes
            // focus.
            .onReceive(
                NotificationCenter.default
                    .publisher(for: UITextField.textDidBeginEditingNotification),
            ) { note in
                if question.isRenaming {
                    (note.object as? UITextField)?.selectAll(nil)
                }
            }
            .alert(
                "Delete \(question.name)?",
                isPresented: $question.isDeleting,
                presenting: question.id,
            ) { id in
                Button("Cancel", role: .cancel) { }
                Button("Delete", role: .destructive) { onDelete(id) }
            } message: { _ in
                Text("This deletes its schedule. Its workouts stay in Workouts.")
            }
    }
}
