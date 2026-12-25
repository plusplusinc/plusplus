import SwiftUI

/// One quiet line about how things are, for as long as they are, floating over a screen's content:
/// its words in the secondary text color on glass. It asks for nothing and takes no touches, so a
/// tap through it lands on what is under it. Its words grow up to the largest size short of the
/// accessibility sizes, as the floating button beside it does: past it, they covered the current
/// exercise's numbers.
struct QuietNotice: View {
    let text: String
    /// On one line, close around it, for the narrow room under the bar.
    var isStrip = false

    /// How far a strip's words shrink to stay on their one line on a narrow phone.
    private static let leastScale = 0.75

    var body: some View {
        Text(text)
            .font(.ppRowDetail)
            .foregroundStyle(.pp(.textSecondary))
            .multilineTextAlignment(.leading)
            .lineLimit(isStrip ? 1 : nil)
            .minimumScaleFactor(isStrip ? Self.leastScale : 1)
            .padding(.horizontal, isStrip ? Spacing.sm : Spacing.md)
            .padding(.vertical, isStrip ? Spacing.xxs : Spacing.sm)
            .glassEffect(.regular, in: .rect(cornerRadius: Radius.card))
            .dynamicTypeSize(...FloatingButton.largestTextSize)
    }
}

extension View {
    /// While `isShown`, `text` as a `QuietNotice` at the view's bottom leading corner, beside the
    /// room of a button floating at the other (`primaryKeyBar(…floating:)`), so it goes inside the
    /// bar. At its tallest it is no taller than `FloatingButtonRoom`, which a list under it leaves
    /// at its end. It fades in and out, and as it floats, nothing moves for it. VoiceOver hears it
    /// as it comes in.
    ///
    /// At the accessibility sizes the current exercise's numbers fill the screen down to its key,
    /// so with `hasRoomUnderBar`, as where the current exercise lands with clear space over its
    /// name, the notice is one line in that space instead, just under the bar.
    public func quietNotice(
        _ text: String,
        isShown: Bool,
        hasRoomUnderBar: Bool = false,
    ) -> some View {
        modifier(QuietNoticePlacement(
            text: text,
            isShown: isShown,
            hasRoomUnderBar: hasRoomUnderBar,
        ))
    }
}

private struct QuietNoticePlacement: ViewModifier {
    let text: String
    let isShown: Bool
    let hasRoomUnderBar: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        let isUnderBar = hasRoomUnderBar && dynamicTypeSize.isAccessibilitySize
        content
            .overlay(alignment: .top) {
                fading(QuietNotice(text: text, isStrip: true), isIn: isShown && isUnderBar)
                    .padding(.horizontal, Spacing.md)
                    .padding(.top, Spacing.xxs)
                    .allowsHitTesting(false)
            }
            .overlay(alignment: .bottom) {
                HStack(alignment: .bottom, spacing: Spacing.sm) {
                    fading(QuietNotice(text: text), isIn: isShown && !isUnderBar)
                    FloatingButtonWidth()
                }
                .padding(.horizontal, Spacing.md)
                .padding(.bottom, Spacing.sm)
                .allowsHitTesting(false)
            }
            .onChange(of: isShown) {
                if isShown {
                    AccessibilityNotification.Announcement(text).post()
                }
            }
    }

    private func fading(_ notice: QuietNotice, isIn: Bool) -> some View {
        ZStack {
            if isIn {
                notice.transition(.opacity)
            }
        }
        .animation(.fade, value: isIn)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#Preview {
    Color.pp(.background)
        .quietNotice("Not saving. Your iPhone may be full.", isShown: true)
}

#Preview("Largest text, under the bar") {
    Color.pp(.background)
        .quietNotice(
            "Not saving. Your iPhone may be full.",
            isShown: true,
            hasRoomUnderBar: true,
        )
        .dynamicTypeSize(.accessibility5)
}
