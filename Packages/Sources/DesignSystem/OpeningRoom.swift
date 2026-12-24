import SwiftUI

/// Its content at its own height while `isOpen`, and none of it otherwise, clipped to the part of
/// that height open as it opens or closes in the change's animation. The content is laid out
/// whole all along, from the top, so nothing in it moves as the room grows.
public struct OpeningRoom<Content: View>: View {
    private let isOpen: Bool
    private let content: Content

    public init(isOpen: Bool, @ViewBuilder content: () -> Content) {
        self.isOpen = isOpen
        self.content = content()
    }

    public var body: some View {
        OpeningLayout(share: isOpen ? 1 : 0) {
            content
                .opacity(isOpen ? 1 : 0)
        }
        .clipped()
        .allowsHitTesting(isOpen)
        .accessibilityShown(isOpen)
    }
}

/// `share` of its one subview's height, animated.
private nonisolated struct OpeningLayout: Layout {
    var share: CGFloat

    var animatableData: CGFloat {
        get { share }
        set { share = newValue }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let size = whole(proposal.width, subviews)
        return CGSize(width: size.width, height: size.height * max(share, 0))
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        for subview in subviews {
            subview.place(
                at: bounds.origin,
                proposal: ProposedViewSize(width: bounds.width, height: nil),
            )
        }
    }

    private func whole(_ width: CGFloat?, _ subviews: Subviews) -> CGSize {
        subviews.first?.sizeThatFits(ProposedViewSize(width: width, height: nil)) ?? .zero
    }
}

#Preview {
    @Previewable @State var isOpen = true
    VStack(spacing: 0) {
        OpeningRoom(isOpen: isOpen) {
            Text("Heart rate").padding(Spacing.md)
        }
        Button("Open or close") {
            withAnimation(.scroll) { isOpen.toggle() }
        }
    }
}
