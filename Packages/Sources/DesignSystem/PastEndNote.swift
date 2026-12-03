import SwiftUI

/// A few quiet words past one end of a list, seen only as the list is pulled past that end, as
/// Routine's workouts: the words centered in a block as tall as the row beside it, in the row
/// detail font and the tertiary gray, with a row line between the block and that row (`RowLine`,
/// at the block's foot past the top end, at its head past the bottom end). It sits outside the
/// list's content (`pastEnd(_:words:height:)`), so it adds no scrollable extent, moves with the
/// rows as they rubber-band, and the scroll view's edge hides it at rest. Decorative: VoiceOver
/// and automation never reach it.
public struct PastEndNote: View {
    private let words: String
    private let edge: VerticalEdge

    /// `words` past the list's `edge`.
    public init(_ words: String, past edge: VerticalEdge) {
        self.words = words
        self.edge = edge
    }

    public var body: some View {
        Text(words)
            .font(.ppRowDetail)
            .foregroundStyle(.pp(.textTertiary))
            .multilineTextAlignment(.center)
            .padding(.horizontal, Spacing.md)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: edge == .top ? .bottom : .top) { RowLine() }
            .allowsHitTesting(false)
            .accessibilityRepresentation { }
    }

    /// The index of the words to show for a new pull, among `count`, at random, never `last`'s
    /// again where there is another to show.
    public static func pick(
        among count: Int,
        after last: Int?,
        using generator: inout some RandomNumberGenerator,
    ) -> Int {
        guard count > 1 else { return 0 }
        let others = (0 ..< count).filter { $0 != last }
        return others.randomElement(using: &generator) ?? 0
    }
}

extension View {
    /// `words` in a `PastEndNote` `height` tall, just past this view's `edge`, outside its frame:
    /// on a scroll view's content, past the content's end, where only a pull past it shows it.
    /// Nothing with no words or no height.
    public func pastEnd(_ edge: VerticalEdge, words: String?, height: CGFloat) -> some View {
        overlay(alignment: edge == .top ? .top : .bottom) {
            if let words, height > 0 {
                PastEndNote(words, past: edge)
                    .frame(height: height)
                    .offset(y: edge == .top ? -height : height)
            }
        }
    }
}

#Preview {
    VStack(spacing: 0) {
        PastEndNote("the before-times", past: .top)
            .frame(height: 100)
        OrderRow(place: 1, title: "Throwing my kids up in the air", hasLine: false)
        PastEndNote("onwards and upwards", past: .bottom)
            .frame(height: 100)
    }
    .padding(.horizontal, Spacing.md)
    .background(Color.pp(.well))
}
