import SwiftUI

extension View {
    /// A row's one swipe action, in the system's look: swiped left, the row shows `title` in red,
    /// or in `tint` where the row goes from a list but nothing is deleted, and a tap on it runs
    /// `action` with `value`. Inside a `swipeActionsContainer()`.
    ///
    /// `swipeActions` written in place builds its actions on every run of the body holding them,
    /// and each build reaches the container as a preference: rows built three times in one frame
    /// log "Bound preference SwipeActionsValuesPreferenceKey tried to update multiple times per
    /// frame" for each row, as an add or a drop did with them. Here SwiftUI usually compares them
    /// with the last and builds them again only when `title`, `value`, `tint`, or `isOn` changed;
    /// not always, so what keeps a row's first layout from logging it is that nothing in that
    /// frame runs its body a third time (`Rail`'s node measures, the workout screen's title).
    ///
    /// So `action` is the one from the last build, not the latest: it should act only on `value`
    /// and on state it reaches through storage (`@State`, an observed object), never on a `let`
    /// or an `@Environment` value of the view that made it, which may be an earlier copy's.
    ///
    /// While `isOn` is false the row has no action, so VoiceOver offers none: disabling a row
    /// stops its swipe opening but leaves the button among its actions. Off, the row still slides
    /// aside to nothing, so a caller turning it off also disables the row. The modifier stays on
    /// either way, so the row keeps its identity as it turns on and off, unless it was swiped open:
    /// SwiftUI has no call to close a swipe, so the row is built anew, closed, on that frame.
    /// Turn it off while the row is still, before any motion of its own, which it would skip.
    public func rowSwipe<Value: Equatable>(
        _ title: LocalizedStringKey,
        value: Value,
        tint: Color? = nil,
        isOn: Bool = true,
        action: @escaping (Value) -> Void,
    ) -> some View {
        modifier(RowSwipe(title: title, value: value, tint: tint, isOn: isOn, action: action))
    }
}

/// `rowSwipe(_:value:tint:isOn:action:)`'s actions, equal while what they show and act on is.
struct RowSwipe<Value: Equatable>: ViewModifier, Equatable {
    let title: LocalizedStringKey
    let value: Value
    var tint: Color?
    let isOn: Bool
    let action: (Value) -> Void

    /// Whether the row is slid aside.
    @State private var isOpen = false
    /// How many times the swipe was turned off while open: the row's identity, new each time.
    @State private var closings = 0

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.title == rhs.title && lhs.value == rhs.value && lhs.tint == rhs.tint
            && lhs.isOn == rhs.isOn
    }

    func body(content: Content) -> some View {
        content
            .swipeActions(edge: .trailing) {
                if isOn {
                    Button(title, role: tint == nil ? .destructive : nil) { action(value) }
                        .tint(tint)
                }
            } onPresentationChanged: { isOpen = $0 }
            .id(closings)
            .onChange(of: isOn) {
                guard !isOn, isOpen else { return }
                isOpen = false
                closings += 1
            }
    }
}
