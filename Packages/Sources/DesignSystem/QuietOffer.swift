import SwiftUI

/// One quiet line offering to show more, standing where that would be: its symbol and words in
/// the secondary text color, wrapping at large text sizes, and a tap target tall. For something
/// the page is whole without; `PromptRow` is the louder one.
public struct QuietOffer: View {
    private let title: String
    private let symbol: String
    private let take: () -> Void

    @ScaledMetric(relativeTo: .subheadline) private var height = Touch.minimum

    public init(_ title: String, symbol: String, take: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.take = take
    }

    public var body: some View {
        Button(action: take) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                Image(systemName: symbol)
                    .accessibilityHidden(true)
                Text(title)
                    .multilineTextAlignment(.leading)
            }
            .font(.ppRowDetail)
            .foregroundStyle(.pp(.textSecondary))
            .frame(maxWidth: .infinity, minHeight: height, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(QuietOfferStyle())
    }
}

/// The line dims under a finger, as a key does (`keyPress(isPressed:)`).
private struct QuietOfferStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .keyPress(isPressed: configuration.isPressed)
    }
}

#Preview {
    QuietOffer("Show heart rate from Apple Health", symbol: "heart") { }
        .padding(Spacing.md)
        .background(Color.pp(.background))
}
