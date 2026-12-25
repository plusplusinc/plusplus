import SwiftUI

/// A few quiet words past one end of a list, seen only as the list is pulled past that end, as
/// Routine's workouts: the words centered in a block as tall as the row beside it, in the row
/// detail font and a finished exercise's gray, with a row line between the block and that row
/// (`RowLine`,
/// at the block's foot past the top end, at its head past the bottom end). It sits outside the
/// list's content (`pastEnd(_:words:height:)`), so it adds no scrollable extent, moves with the
/// rows as they rubber-band, and the scroll view's edge hides it at rest. Decorative: VoiceOver
/// and automation never reach it.
public struct PastEndNote: View {
    static let ink = ColorToken.textQuiet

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
            .foregroundStyle(.pp(Self.ink))
            .multilineTextAlignment(.center)
            .padding(.horizontal, Spacing.md)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: edge == .top ? .bottom : .top) { RowLine() }
            .allowsHitTesting(false)
            .accessibilityShown(false)
    }

    /// The words to show for a new pull, among `words`, at random, never `last` again where there
    /// are others to show; nil only with none.
    public static func pick(
        among words: [String],
        after last: String?,
        using generator: inout some RandomNumberGenerator,
    ) -> String? {
        words.filter { $0 != last }.randomElement(using: &generator) ?? words.first
    }
}

extension View {
    /// `words` in a `PastEndNote` `height` tall, just past this view's `edge`, outside its frame:
    /// on a scroll view's content, past the content's end, where only a pull past it shows it.
    /// Nothing with no words or no height.
    public func pastEnd(_ edge: VerticalEdge, words: String?, height: CGFloat) -> some View {
        overlay(alignment: edge == .top ? .top : .bottom) {
            words.flatMap { height > 0 ? $0 : nil }.map {
                PastEndNote($0, past: edge)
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
