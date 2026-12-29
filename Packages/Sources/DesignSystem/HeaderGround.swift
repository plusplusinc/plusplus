import SwiftUI

extension View {
    /// The ground of what stays at the top over this scroll view, its navigation bar and any bar
    /// under that: the screen's own background, solid, the content fading out into it just under
    /// (`fadesUnderHeader()`). In place of the system's top edge effect, whose hard edge is a
    /// lighter band with a hairline and whose soft one blurs. On the scroll view itself, inside
    /// any `safeAreaBar`, whose room the ground fills too.
    ///
    /// `fades` is false where the content brings its own fade, for a row that stays under the bar
    /// (`pinnedUnderBar()`).
    @ViewBuilder
    public func headerGround(fades: Bool = true) -> some View {
        let bare = scrollEdgeEffectHidden(true, for: .top)
            .overlay(alignment: .top) {
                Color.clear
                    .frame(height: 0)
                    .background(Color.pp(.background), ignoresSafeAreaEdges: .top)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        if fades {
            bare.fadesUnderHeader()
        } else {
            bare
        }
    }

    /// A row of a vertical scroll view that stays under the navigation bar once it reaches it,
    /// moved down by what has scrolled past, over the rows below. Its ground runs from where the
    /// row is laid out down to where it has moved, so the bar and the row sit on one ground, which
    /// never covers what is laid out above the row. The rows fade out into it just under the row,
    /// a fade that comes in as the row starts to move.
    /// The system's top edge effect knows the navigation bar alone: its hard edge drew a line over
    /// the row, and its soft one blurred the row's top.
    public func pinnedUnderBar() -> some View {
        // Each part is moved on its own, over the row's laid-out frame, not inside a moved view,
        // whose frame would read as already moved.
        visualEffect { row, place in row.offset(y: place.scrolledPast) }
            .background {
                Color.pp(.background)
                    .visualEffect { ground, place in
                        ground.scaleEffect(
                            y: 1 + place.scrolledPast / max(place.size.height, 1),
                            anchor: .top,
                        )
                    }
            }
            .background {
                Color.clear
                    .overlay(alignment: .bottom) {
                        LinearGradient(
                            colors: [Color.pp(.background), Color.pp(.background).opacity(0)],
                            startPoint: .top,
                            endPoint: .bottom,
                        )
                        .frame(height: Spacing.md)
                        .offset(y: Spacing.md)
                    }
                    .visualEffect { fade, place in
                        fade
                            .offset(y: place.scrolledPast)
                            .opacity(min(place.scrolledPast / Spacing.md, 1))
                    }
                    .allowsHitTesting(false)
            }
    }

    /// What is laid out above a `pinnedUnderBar()` row, a large title: blurs and fades as it
    /// slides under the navigation bar, gone once it is all under.
    public func fadesUnderBar() -> some View {
        visualEffect { title, place in
            let under = min(place.scrolledPast / max(place.size.height, 1), 1)
            return title
                .blur(radius: under * Spacing.sm)
                .opacity(1 - under)
        }
    }
}

extension GeometryProxy {
    /// How far a view's top has scrolled past the top of its scroll view, under the bar.
    fileprivate var scrolledPast: CGFloat {
        max(0, -frame(in: .scrollView(axis: .vertical)).minY)
    }
}

#if os(iOS)
#Preview {
    NavigationStack {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(0 ..< 30) { index in
                    Text("Row \(index)").padding()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .defaultScrollAnchor(.center)
        .headerGround()
        .background { Color.pp(.background).ignoresSafeArea() }
        .navigationTitle("Rows")
        .navigationBarTitleDisplayMode(.inline)
    }
}
#endif
