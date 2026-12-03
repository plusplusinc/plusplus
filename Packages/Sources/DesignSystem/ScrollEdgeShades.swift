import SwiftUI

extension View {
    /// A soft shadow at each edge of this scroll view where its content goes on past it: in the
    /// `shadow` color, `Spacing.md` deep, fading to nothing. Each comes in as the content scrolls
    /// away from that end, fully by `ScrollEdgeShades.ramp`, and goes as it scrolls back, so
    /// neither shows where there is nothing more that way, or in the stretch past an end. The top
    /// one's corners round as `topRadius`, so it stays inside a card's corners.
    public func scrollEdgeShades(topRadius: CGFloat = 0) -> some View {
        modifier(ScrollEdgeShades(topRadius: topRadius))
    }
}

struct ScrollEdgeShades: ViewModifier {
    let topRadius: CGFloat
    @State private var more = ScrollMore()

    /// How far the content scrolls from an end for its shade to show fully.
    static let ramp = Spacing.lg
    static let depth = Spacing.md

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: ScrollMore.self, of: ScrollMore.init) { more = $1 }
            .overlay(alignment: .top) {
                shade(from: .top, to: .bottom, showing: more.above)
                    .clipShape(UnevenRoundedRectangle(
                        topLeadingRadius: topRadius,
                        topTrailingRadius: topRadius,
                        style: .continuous,
                    ))
            }
            .overlay(alignment: .bottom) {
                shade(from: .bottom, to: .top, showing: more.below)
            }
    }

    private func shade(
        from start: UnitPoint,
        to end: UnitPoint,
        showing amount: CGFloat,
    ) -> some View {
        LinearGradient(
            colors: [.pp(.shadow), .pp(.shadow).opacity(0)],
            startPoint: start,
            endPoint: end,
        )
        .frame(height: Self.depth)
        .opacity(Double(min(amount / Self.ramp, 1)))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// How much of a scroll view's content is past each edge of what it shows, never less than none.
nonisolated struct ScrollMore: Equatable {
    var above: CGFloat = 0
    var below: CGFloat = 0

    init() { }

    init(_ geometry: ScrollGeometry) {
        self.init(
            visible: geometry.visibleRect.minY ... geometry.visibleRect.maxY,
            content: geometry.contentSize.height,
        )
    }

    init(visible: ClosedRange<CGFloat>, content: CGFloat) {
        above = max(0, visible.lowerBound)
        below = max(0, content - visible.upperBound)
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
