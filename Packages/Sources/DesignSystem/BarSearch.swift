#if os(iOS)
import SwiftUI

/// Search in a screen's navigation bar as `BarSearchField`, one trailing bar item holding the
/// round search button that spans the bar between its margins while the field is open. A bar
/// item hugs its content, so the item gets its width from the screen's. With no `leading`, as a
/// pushed screen beside the system's back button, the bar shows the screen's own inline title at
/// rest, so a push or a pop slides it as on any screen; while the item spans the bar, the bar's
/// title is taken away in the update the item's copy of it arrives in, and given back in the one
/// it goes in. With a `leading` button, as a sheet's Close, the item spans the bar always,
/// drawing the button and the title itself: a leading item of the bar's own beside it left no
/// room for the open field, which reaching over it took no taps there.
public struct BarSearch<Leading: View>: ViewModifier {
    @Binding var text: String
    let title: LocalizedStringKey
    let leading: Leading
    let onOpen: () -> Void
    /// Room the bar keeps at its leading edge for a button of its own, as the system's back
    /// button on a pushed screen: the item spans the rest.
    let leadingRoom: CGFloat
    /// Whether the field is open, for a host that opens or closes it itself, as Equipment's
    /// Create row does; nil keeps it here.
    let isOpenByHost: Binding<Bool>?
    /// The field's Return.
    let onSubmit: () -> Void

    /// The screen's width, which the item spans but for the bar's margins.
    @State private var width: CGFloat = 0
    /// Held here, not in the item: the bar reads its item's elements again only as the host's
    /// state changes (`BarSearchField`).
    @State private var isOpen = false
    @State private var isSpanning: Bool

    public init(
        text: Binding<String>,
        title: LocalizedStringKey,
        leading: Leading,
        onOpen: @escaping () -> Void,
        leadingRoom: CGFloat = 0,
        isOpenByHost: Binding<Bool>? = nil,
        onSubmit: @escaping () -> Void = { },
    ) {
        self.init(
            text: text,
            title: title,
            leading: leading,
            onOpen: onOpen,
            leadingRoom: leadingRoom,
            isOpenByHost: isOpenByHost,
            onSubmit: onSubmit,
            spanningAtRest: false,
        )
    }

    /// `spanningAtRest` holds the item across the bar with the field closed, as at the close's
    /// last frame, for a test to set beside the bar at rest.
    init(
        text: Binding<String>,
        title: LocalizedStringKey,
        leading: Leading,
        onOpen: @escaping () -> Void,
        leadingRoom: CGFloat,
        isOpenByHost: Binding<Bool>?,
        onSubmit: @escaping () -> Void,
        spanningAtRest: Bool,
    ) {
        _text = text
        self.title = title
        self.leading = leading
        self.onOpen = onOpen
        self.leadingRoom = leadingRoom
        self.isOpenByHost = isOpenByHost
        self.onSubmit = onSubmit
        _isSpanning = State(initialValue: spanningAtRest)
    }

    /// Whether the field is open: the host's when it holds it, else this modifier's own.
    private var open: Binding<Bool> {
        isOpenByHost ?? $isOpen
    }

    /// Whether the item spans the bar always, drawing `leading` and the title.
    private var spansAlways: Bool {
        Leading.self != EmptyView.self
    }

    private var spans: Bool {
        spansAlways || BarSearchField<Leading>.spans(
            isOpen: open.wrappedValue,
            isSpanning: isSpanning,
        )
    }

    public func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
            .toolbar(removing: spans ? .title : nil)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    BarSearchField(
                        text: $text,
                        // `BarSearchField` turns it inside the open's animation, so `onOpen`
                        // runs in that transaction, not after it, as an `onChange` would.
                        isOpen: Binding {
                            open.wrappedValue
                        } set: { isOpening in
                            open.wrappedValue = isOpening
                            if isOpening {
                                onOpen()
                            }
                        },
                        isSpanning: spansAlways ? .constant(true) : $isSpanning,
                        prompt: "Search",
                        width: width - 2 * Spacing.md - leadingRoom,
                        title: title,
                        leadingRoom: leadingRoom,
                        onSubmit: onSubmit,
                    ) { leading }
                }
                .sharedBackgroundVisibility(.hidden)
            }
            // As the system's search does: a drag down the list drops the keyboard.
            .scrollDismissesKeyboard(.immediately)
    }
}

#Preview {
    @Previewable @State var text = ""
    NavigationStack {
        List(0 ..< 20, id: \.self) { Text("Row \($0)") }
            .navigationTitle("Add exercise")
            .navigationBarTitleDisplayMode(.inline)
            .modifier(BarSearch(
                text: $text,
                title: "Add exercise",
                leading: GlassCloseButton("Close") { },
                onOpen: { },
            ))
    }
}
#endif
