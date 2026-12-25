import SwiftUI

/// One quiet line about how things are, for as long as they are, floating over a screen's content:
/// its words in the secondary text color on glass, wrapping at large text sizes. It asks for
/// nothing and takes no touches, so a tap through it lands on what is under it.
struct QuietNotice: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.ppRowDetail)
            .foregroundStyle(.pp(.textSecondary))
            .multilineTextAlignment(.leading)
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.sm)
            .glassEffect(.regular, in: .rect(cornerRadius: Radius.card))
    }
}

extension View {
    /// While `isShown`, `text` as a `QuietNotice` at the view's bottom leading corner, beside the
    /// room of a button floating at the other (`primaryKeyBar(…floating:)`), so it goes inside the
    /// bar. It fades in and out, and as it floats, nothing moves for it. VoiceOver hears it as it
    /// comes in.
    public func quietNotice(_ text: String, isShown: Bool) -> some View {
        modifier(QuietNoticePlacement(text: text, isShown: isShown))
    }
}

private struct QuietNoticePlacement: ViewModifier {
    let text: String
    let isShown: Bool

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                HStack(alignment: .bottom, spacing: Spacing.sm) {
                    ZStack {
                        if isShown {
                            QuietNotice(text: text)
                                .transition(.opacity)
                        }
                    }
                    .animation(.fade, value: isShown)
                    .frame(maxWidth: .infinity, alignment: .leading)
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
}

#Preview {
    Color.pp(.background)
        .quietNotice("Not saving. Your iPhone may be full.", isShown: true)
}
