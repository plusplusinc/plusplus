import SwiftUI

extension View {
    /// A soft shadow at each edge of this scroll view where its content goes on past it: in the
    /// `shadow` color, `Spacing.md` deep, fading to nothing. Each comes in as the content scrolls
    /// away from that end, fully by `ScrollEdgeShades.ramp`, and goes as it scrolls back, so
    /// neither shows where there is nothing more that way, or in the stretch past an end. The top
    /// one's corners round as `topRadius`, so it stays inside a card's corners. `edges` leaves out
    /// an end that runs off the screen, where a shade would sit above the home indicator.
    public func scrollEdgeShades(
        _ edges: Edge.Set = .vertical,
        topRadius: CGFloat = 0,
    ) -> some View {
        modifier(ScrollEdgeShades(edges: edges, topRadius: topRadius))
    }

    /// What stays at the top over this scroll view, on its own ground above it: the content fades
    /// out into that ground as it goes under, a fade `Spacing.md` deep in the screen's own
    /// background, which comes in over as much scroll and goes as the content comes back. The one
    /// look of a fixed header, which `headerGround()` gives a navigation bar.
    public func fadesUnderHeader() -> some View {
        modifier(ScrollEdgeShades(
            edges: .top,
            color: .background,
            ramp: ScrollEdgeShades.depth,
        ))
    }
}

struct ScrollEdgeShades: ViewModifier {
    let edges: Edge.Set
    var topRadius: CGFloat = 0
    var color = ColorToken.shadow
    /// How far the content scrolls from an end for its shade to show fully.
    var ramp = Self.ramp
    @State private var more = ScrollMore()

    static let ramp = Spacing.lg
    nonisolated static let depth = Spacing.md

    func body(content: Content) -> some View {
        content
            // Held to the ramp, so the shades' state changes only near an end.
            .onScrollGeometryChange(for: ScrollMore.self) {
                ScrollMore(ScrollExtent($0), upTo: ramp)
            } action: {
                more = $1
            }
            .overlay(alignment: .top) {
                shade(from: .top, to: .bottom, showing: edges.contains(.top) ? more.above : 0)
                    .clipShape(UnevenRoundedRectangle(
                        topLeadingRadius: topRadius,
                        topTrailingRadius: topRadius,
                        style: .continuous,
                    ))
            }
            .overlay(alignment: .bottom) {
                shade(from: .bottom, to: .top, showing: edges.contains(.bottom) ? more.below : 0)
            }
    }

    private func shade(
        from start: UnitPoint,
        to end: UnitPoint,
        showing amount: CGFloat,
    ) -> some View {
        LinearGradient(
            colors: [.pp(color), .pp(color).opacity(0)],
            startPoint: start,
            endPoint: end,
        )
        .frame(height: Self.depth)
        .opacity(Double(min(amount / ramp, 1)))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// How much of a scroll view's content is past each edge of what it shows, never less than none
/// nor more than `ramp`, past which a shade shows no more.
struct ScrollMore: Equatable {
    var above: CGFloat = 0
    var below: CGFloat = 0

    init() { }

    init(_ extent: ScrollExtent, upTo ramp: CGFloat) {
        above = min(extent.contentAbove, ramp)
        below = min(extent.contentBelow, ramp)
    }
}

#Preview {
    ScrollView {
        VStack(spacing: 0) {
            ForEach(0 ..< 20) { index in
                Text("Row \(index)")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
            }
        }
    }
    .frame(height: 300)
    .scrollEdgeShades(topRadius: Radius.card)
    .background(Color.pp(.well), in: .rect(cornerRadius: Radius.card))
    .padding()
    .background(Color.pp(.background))
}
