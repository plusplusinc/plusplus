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
/// room for the open field, which reaching over it took no taps there. A screen whose large title
/// scrolls in its content, as Workouts', says when the small one shows (`isTitleShown`) and what a
/// tap on it does (`onScrollToTop`).
public struct BarSearch<Leading: View>: ViewModifier {
    @Binding var text: String
    let title: LocalizedStringKey
    /// Whether the drawn title shows while the field is closed: false until a large title has
    /// scrolled under the bar.
    let isTitleShown: Bool
    /// What a tap on the drawn title does, as scrolling to the top; nil leaves it untappable.
    let onScrollToTop: (() -> Void)?
    let leading: Leading
    /// Runs as the field comes in, inside its animation, not after it, as an `onChange` would.
    let onOpen: () -> Void
    /// Room the bar keeps at its leading edge for a button of its own, as the system's back
    /// button on a pushed screen: the item spans the rest.
    let leadingRoom: CGFloat
    /// Where the search is, for a host that closes it itself, as Equipment does once a piece is
    /// made; nil keeps it here.
    let phaseByHost: Binding<BarSearchPhase>?
    /// The field's Return.
    let onSubmit: () -> Void

    /// The screen's width, which the item spans but for the bar's margins.
    @State private var width: CGFloat = 0
    /// Held here, not in the item: the bar reads its item's elements again only as the host's
    /// state changes (`BarSearchField`).
    @State private var ownPhase: BarSearchPhase

    public init(
        text: Binding<String>,
        title: LocalizedStringKey,
        isTitleShown: Bool = true,
        onScrollToTop: (() -> Void)? = nil,
        leading: Leading,
        onOpen: @escaping () -> Void = { },
        leadingRoom: CGFloat = 0,
        phaseByHost: Binding<BarSearchPhase>? = nil,
        onSubmit: @escaping () -> Void = { },
    ) {
        self.init(
            text: text,
            title: title,
            isTitleShown: isTitleShown,
            onScrollToTop: onScrollToTop,
            leading: leading,
            onOpen: onOpen,
            leadingRoom: leadingRoom,
            phaseByHost: phaseByHost,
            onSubmit: onSubmit,
            startingAt: .closed,
        )
    }

    /// `startingAt` holds the search at a phase, as `closing` for the close's last frame, for a
    /// test to set beside the bar at rest.
    init(
        text: Binding<String>,
        title: LocalizedStringKey,
        isTitleShown: Bool = true,
        onScrollToTop: (() -> Void)? = nil,
        leading: Leading,
        onOpen: @escaping () -> Void,
        leadingRoom: CGFloat,
        phaseByHost: Binding<BarSearchPhase>?,
        onSubmit: @escaping () -> Void,
        startingAt phase: BarSearchPhase,
    ) {
        _text = text
        self.title = title
        self.isTitleShown = isTitleShown
        self.onScrollToTop = onScrollToTop
        self.leading = leading
        self.onOpen = onOpen
        self.leadingRoom = leadingRoom
        self.phaseByHost = phaseByHost
        self.onSubmit = onSubmit
        _ownPhase = State(initialValue: phase)
    }

    /// The host's phase when it holds it, else this modifier's own.
    private var phase: Binding<BarSearchPhase> {
        phaseByHost ?? $ownPhase
    }

    private var spans: Bool {
        BarSearchField<Leading>.spansAlways || phase.wrappedValue.spansBar
    }

    public func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
            .toolbar(removing: spans ? .title : nil)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    BarSearchField(
                        text: $text,
                        phase: phase,
                        prompt: "Search",
                        width: width - 2 * Spacing.md - leadingRoom,
                        title: title,
                        isTitleShown: isTitleShown,
                        onScrollToTop: onScrollToTop,
                        leadingRoom: leadingRoom,
                        onOpen: onOpen,
                        onSubmit: onSubmit,
                    ) { leading }
                        .hiddenBehindDrawer()
                }
                .sharedBackgroundVisibility(.hidden)
            }
            // As the system's search does: a drag down the list drops the keyboard.
            .scrollDismissesKeyboard(.immediately)
    }
}

extension Binding<String> {
    /// A bar search's text over the scroll view at `position`: each change to it, typed or
    /// cleared, also puts the rows at their top, on the first match, since a list keeps its scroll
    /// as its rows change. At the write, not from a change of the text, which can be skipped, and
    /// only for new text: the field also writes back what it holds.
    ///
    /// For the host to give `BarSearch`, whose own `scrollPosition` outside the filters' bar
    /// would scroll that bar back too. No position moves a `List`: Add exercise's
    /// takes a new identity when scrolled.
    public func showingTop(of position: Binding<ScrollPosition>) -> Self {
        Self { wrappedValue } set: { changed in
            guard changed != wrappedValue else { return }
            wrappedValue = changed
            position.wrappedValue.scrollTo(edge: .top)
        }
    }
}

extension UIApplication {
    /// Ends a bar search's editing at a tap that pushes a screen or raises a sheet, so the
    /// keyboard goes down with it, as the system's search does; back on the list, search stays
    /// open with its text, keyboard down. Through the responder chain: the field is in a bar item,
    /// hosted apart from the list, and a `FocusState` of the list's bound to it never took focus as
    /// it opened.
    public func dropKeyboard() {
        sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil,
            from: nil,
            for: nil,
        )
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
