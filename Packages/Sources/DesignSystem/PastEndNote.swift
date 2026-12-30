import SwiftUI

/// A few quiet words past the end of a page, seen only as the page is pulled past it, as
/// Routine's: centered, in the row detail font and a finished exercise's gray. They sit outside
/// the page's content (`pastEnd(words:below:)`), so they add no scrollable extent, move with it as
/// it rubber-bands, and are off the screen at rest. Decorative: VoiceOver and automation never
/// reach them.
public struct PastEndNote: View {
    static let ink = ColorToken.textQuiet

    private let words: String

    public init(_ words: String) {
        self.words = words
    }

    public var body: some View {
        Text(words)
            .font(.ppRowDetail)
            .foregroundStyle(.pp(Self.ink))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(Spacing.md)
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
    /// `words` in a `PastEndNote` past this view's bottom edge, outside its frame: on a page's
    /// content, where only a pull past its end shows them. `inset` is the room the page shows
    /// under its content's end, over the home indicator, which they start below.
    public func pastEnd(words: String?, below inset: CGFloat) -> some View {
        overlay(alignment: .bottom) {
            // The guide goes on the optional: an overlay doesn't see one set inside it.
            words.map { PastEndNote($0).padding(.top, inset) }
                .alignmentGuide(.bottom) { $0[.top] }
        }
    }
}

#Preview {
    Card {
        SubroutineRow("Throwing my kids up in the air", length: "20 min")
    }
    .pastEnd(words: "onwards and upwards", below: 0)
    .padding(Spacing.md)
    .padding(.bottom, Spacing.xl)
    .background(Color.pp(.background))
}
