import SwiftUI

/// What opens in place under a row, from its top down, and shuts the same way: as tall as its
/// `openness` has it, so whatever is under it moves exactly as far. It isn't there while shut, nor
/// is any state in it, which ends once it has closed; with `isKept` it is, unseen.
///
/// Open and shut it in `Animation.unfold`. With Reduce Motion change it with no animation: what
/// opens has its height at once, and fades in. Stack folds in a `FoldStack`, not a `VStack`.
public struct Fold<Content: View>: View {
    private let isOpen: Bool
    private let isKept: Bool
    private let content: Content

    public init(isOpen: Bool, isKept: Bool = false, @ViewBuilder content: () -> Content) {
        self.isOpen = isOpen
        self.isKept = isKept
        self.content = content()
    }

    public var body: some View {
        Unfolding(openness: isOpen ? 1 : 0, isKept: isKept, content: content)
    }
}

extension Animation {
    /// An exercise opening or closing in its list. No overshoot: the list is drawn lifted by as
    /// much as a fold has yet to close, and the two have to end together.
    public static let unfold = Animation.smooth(duration: Motion.scroll)
}

private struct Unfolding<Content: View>: View, Animatable {
    var openness: CGFloat
    let isKept: Bool
    let content: Content

    nonisolated var animatableData: CGFloat {
        get { openness }
        set { openness = newValue }
    }

    var body: some View {
        FoldLayout(openness: openness) {
            if isKept {
                content
                    .opacity(openness)
                    .accessibilityHidden(openness == 0)
            } else if openness > 0 {
                content
                    .modifier(FadesIn())
                    .opacity(openness)
            }
        }
        .clipped()
        .allowsHitTesting(openness > 0)
    }
}

/// Comes in at once or, with Reduce Motion, where nothing opens, in a fade.
private struct FadesIn: ViewModifier {
    @State private var isIn = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(isIn || !reduceMotion ? 1 : 0)
            .onAppear {
                withAnimation(reduceMotion ? .fade : nil) { isIn = true }
            }
    }
}

/// Its one view at the width given and its own height, showing `openness` of that.
private struct FoldLayout: Layout {
    let openness: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let size = subviews.first?.sizeThatFits(offer(proposal.width)) ?? .zero
        return CGSize(
            width: proposal.width ?? size.width,
            height: size.height * min(max(openness, 0), 1),
        )
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        subviews.first?.place(at: bounds.origin, proposal: offer(bounds.width))
    }

    private func offer(_ width: CGFloat?) -> ProposedViewSize {
        ProposedViewSize(width: width, height: nil)
    }
}
