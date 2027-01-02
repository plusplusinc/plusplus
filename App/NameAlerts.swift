import SwiftUI

/// What the menu of a named card, such as a subroutine's on Routine, asked for (`NameAlerts`):
/// which one, and its name, for Rename to change and Delete to say. Both outlast the alert, which
/// still shows them as it goes.
struct NameQuestion<ID> {
    private(set) var id: ID?
    var name = ""
    var isRenaming = false
    var isDeleting = false

    mutating func rename(_ id: ID, named name: String) {
        self = Self(id: id, name: name, isRenaming: true)
    }

    mutating func delete(_ id: ID, named name: String) {
        self = Self(id: id, name: name, isDeleting: true)
    }
}

/// The two alerts of a named card's menu. `renameTitle`'s has its name in a field, selected, and
/// Save, which calls `onRename`, is off while `canName` refuses what is there. Delete's asks
/// `deleteTitle`, the kind of thing and its name, over what goes and what stays,
/// `deleteMessage`; confirmed, it calls `onDelete`.
struct NameAlerts<ID>: ViewModifier {
    @Binding var question: NameQuestion<ID>
    let renameTitle: LocalizedStringKey
    let deleteTitle: (String) -> String
    let deleteMessage: LocalizedStringKey
    let canName: (String) -> Bool
    let onRename: (ID, String) -> Void
    let onDelete: (ID) -> Void

    func body(content: Content) -> some View {
        content
            .alert(
                renameTitle,
                isPresented: $question.isRenaming,
                presenting: question.id,
            ) { id in
                TextField("Name", text: $question.name)
                Button("Cancel", role: .cancel) { }
                Button("Save") { onRename(id, question.name) }
                    .disabled(!canName(question.name))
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
                deleteTitle(question.name),
                isPresented: $question.isDeleting,
                presenting: question.id,
            ) { id in
                Button("Cancel", role: .cancel) { }
                Button("Delete", role: .destructive) { onDelete(id) }
            } message: { _ in
                Text(deleteMessage)
            }
    }
}
