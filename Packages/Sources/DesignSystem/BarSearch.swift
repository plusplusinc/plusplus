#if os(iOS)
import SwiftUI

/// Search in a screen's navigation bar as `BarSearchField`, one trailing bar item holding the
/// round search button that spans the bar between its margins while the field is open. A bar
/// item hugs its content, so the item gets its width from the screen's. At rest the bar shows
/// the screen's own inline title, and `leading` in a leading item of its own, so a push or a pop
/// slides the title as on any screen; while the item spans the bar, the bar's title and leading
/// item are taken away in the update the item's copies of them arrive in, and given back in the
/// one they go in.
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
    /// The leading item's width, which the spanning item leaves it.
    @State private var leadingWidth: CGFloat = 0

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

    private var spans: Bool {
        BarSearchField<Leading>.spans(isOpen: open.wrappedValue, isSpanning: isSpanning)
    }

    public func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
            .toolbar(removing: spans ? .title : nil)
            .toolbar {
                if Leading.self != EmptyView.self {
                    // Kept while the item spans the bar, its content gone: the bar takes a toolbar
                    // item's coming and going as a change of its layout. It keeps its room, which
                    // the spanning item leaves it (`coveredRoom`).
                    ToolbarItem(placement: .topBarLeading) {
                        leading
                            .onGeometryChange(for: CGFloat.self, of: \.size.width) {
                                leadingWidth = $0
                            }
                            .opacity(spans ? 0 : 1)
                            .allowsHitTesting(!spans)
                            .accessibilityShown(!spans)
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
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
                        isSpanning: $isSpanning,
                        prompt: "Search",
                        width: width - 2 * Spacing.md - leadingRoom,
                        title: title,
                        leadingRoom: leadingRoom,
                        coveredRoom: Leading.self == EmptyView.self ? 0 : leadingWidth + Spacing.lg,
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
