import SwiftUI

/// The quiet tag beside a `ValueRow`'s value ("Auto"). Always laid out, so nothing moves as it
/// shows or hides; hidden, VoiceOver skips it.
struct ValueRowTag: View {
    let tag: String
    let isShown: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let label = Text(tag)
            // Never cut short: a row shares its room evenly between the tag and the value, so
            // beside a value narrower than it, as a rest of "1m", it read "A…".
            .fixedSize()
            .font(.ppCaption)
            .foregroundStyle(.pp(.textSecondary))
            .padding(.horizontal, Spacing.sm)
            .padding(.vertical, Spacing.xxs)
            .background(Color.pp(.background), in: .rect(cornerRadius: Radius.sm))
        Group {
            if reduceMotion {
                // Only the fade animates: the tag's place beside a new number changes at once,
                // with it.
                label.animation(Animation.quickChange) {
                    $0.opacity(isShown ? 1 : 0)
                }
            } else {
                label.opacity(isShown ? 1 : 0)
            }
        }
        .accessibilityShown(isShown)
    }
}

#Preview {
    ValueRowTag(tag: "Auto", isShown: true)
        .padding()
        .background(Color.pp(.surface))
}
