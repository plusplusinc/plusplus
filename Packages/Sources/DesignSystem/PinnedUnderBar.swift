import SwiftUI

extension View {
    /// A row of a vertical scroll view that stays under the navigation bar once it reaches it,
    /// moved down by what has scrolled past, over the rows below. Its ground runs from where the
    /// row is laid out down to where it has moved, so the bar and the row sit on one ground, which
    /// never covers what is laid out above the row. The rows fade out into it just under the row,
    /// a fade that comes in as the row starts to move.
    ///
    /// For a scroll view with the system's top edge effect hidden: it knows the navigation bar
    /// alone, so its hard edge drew a line over the row, and its soft one blurred the row's top.
    /// While `isOn` is false it scrolls away with the rest.
    public func pinnedUnderBar(_ isOn: Bool = true) -> some View {
        // Each part is moved on its own, over the row's laid-out frame, not inside a moved view,
        // whose frame would read as already moved.
        visualEffect { row, place in row.offset(y: isOn ? place.scrolledPast : 0) }
            .background {
                Color.pp(.background)
                    .visualEffect { ground, place in
                        ground.scaleEffect(
                            y: 1 + (isOn ? place.scrolledPast : 0) / max(place.size.height, 1),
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
                            .opacity(isOn ? min(place.scrolledPast / Spacing.md, 1) : 0)
                    }
                    .allowsHitTesting(false)
            }
    }

    /// What is laid out above a `pinnedUnderBar()` row, a large title: blurs and fades as it
    /// slides under the navigation bar, as the system's hidden edge effect would have it, gone
    /// once it is all under, or `within` that far.
    public func fadesUnderBar(_ isOn: Bool = true, within: CGFloat = .infinity) -> some View {
        visualEffect { title, place in
            let under = isOn ? min(place.scrolledPast / max(min(place.size.height, within), 1), 1) :
                0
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
