/// Whether an `EditableTitle` is being edited, which its field alone says, as it takes focus and
/// gives it up. The caller keeps one, reads it, and can ask for the edit to end.
///
/// Asking is not ending: the field gives up focus only once SwiftUI's update has ended
/// (`TitleTextView.Coordinator.moveFocus(of:)`), and what it takes in until then, a key or a
/// correction the keyboard makes as it goes, is still typed into an open edit, so it is saved.
public struct TitleEdit: Equatable {
    enum Request {
        case begin
        case end
    }

    public private(set) var isEditing = false
    /// What the field has been asked for and has not yet done.
    private(set) var request: Request?

    public init() { }

    /// Asks the field to end the edit. With none open it asks for nothing, and takes back a
    /// `begin()` the field has not acted on.
    public mutating func end() {
        request = isEditing ? .end : nil
    }

    /// Asks the field to start an edit, for a tap that lands beside it.
    mutating func begin() {
        request = isEditing ? nil : .begin
    }

    /// The field took focus or gave it up, or could not do as it was asked: either way, nothing
    /// is asked of it any more.
    mutating func fieldFocus(is isFocused: Bool) {
        isEditing = isFocused
        request = nil
    }
}
