#if os(iOS)
import SwiftUI

extension View {
    /// A bar's key with a small tab standing out of its top edge, in the middle: a few quiet
    /// `words` on what the key does, as "In 2 days" on "Start early"; none, and it is the key
    /// alone. The tab is part of the key's height, so it goes down, comes up, and fades with it,
    /// and the button floating above the key clears it. It runs on down behind the key, which
    /// pressed goes down in front of it. New words come and go with the key's.
    public func keyTab(_ words: String?) -> some View {
        modifier(KeyTab(words: words))
    }
}

private struct KeyTab: ViewModifier {
    let words: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How far the tab goes on behind the key's top edge.
    private static let behind = PrimaryKeyButtonStyle.ledge + Spacing.sm

    func body(content: Content) -> some View {
        VStack(spacing: 0) {
            if let words {
                tab(words)
                    .transition(
                        reduceMotion ? .opacity : .offset(y: Spacing.lg)
                            .combined(with: .opacity),
                    )
            }
            content.zIndex(1)
        }
        .animation(reduceMotion ? .fade : .roll, value: words)
    }

    private func tab(_ words: String) -> some View {
        Text(words)
            .font(.ppRowDetail)
            .foregroundStyle(.pp(.textPrimary))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.xs)
            .padding(.bottom, Self.behind)
            .background(
                Color.pp(.pill),
                in: .rect(topLeadingRadius: Radius.key, topTrailingRadius: Radius.key),
            )
            .padding(.bottom, -Self.behind)
            // Clear of the key's round ends.
            .padding(.horizontal, Spacing.xl)
            // The key says it.
            .accessibilityHidden(true)
    }
}

#Preview {
    VStack(spacing: Spacing.lg) {
        Button("Start early", systemImage: "play.fill") { }.keyTab("In 2 days")
        Button("Start", systemImage: "play.fill") { }.keyTab(nil)
    }
    .buttonStyle(.primaryKey)
    .padding()
    .background(Color.pp(.background))
}
#endif
