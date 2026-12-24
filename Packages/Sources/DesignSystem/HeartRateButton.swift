#if os(iOS)
import SwiftUI

/// The heart rate in a workout's bar, in glass of its own as tall as the time key's: the heart
/// and the number, or what stands for them (`HeartRateLabel`). A tap shows or hides what is known
/// of it in a popover under the button; while that shows, the button is filled brighter.
public struct HeartRateButton: View {
    private let face: HeartRateFace
    private let spoken: String
    private let isOn: Bool
    private let action: () -> Void

    /// `spoken` is how VoiceOver reads `face`, after "Heart rate, ".
    public init(
        _ face: HeartRateFace,
        spoken: String,
        isOn: Bool,
        action: @escaping () -> Void,
    ) {
        self.face = face
        self.spoken = spoken
        self.isOn = isOn
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HeartRateLabel(face)
        }
        .buttonStyle(Glass(isOn: isOn))
        .accessibilityLabel("Heart rate, \(spoken)")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private struct Glass: ButtonStyle {
        let isOn: Bool
        @ScaledMetric(relativeTo: .body) private var height = Touch.minimum
        /// How much of the text's color fills it while on.
        private static let fill = 0.2

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .padding(.horizontal, Spacing.md)
                .frame(height: height)
                // The color's own opacity changes, not the capsule's: glass drew a capsule fading
                // in
                // it solid white until the fade was over.
                .background(Color.pp(.textPrimary).opacity(isOn ? Self.fill : 0), in: .capsule)
                .animation(.fade, value: isOn)
                .contentShape(.capsule)
                .glassEffect(.regular.interactive(), in: .capsule)
        }
    }
}

#Preview {
    VStack(spacing: Spacing.md) {
        let face = HeartRateFace.reading("124", rate: 124)
        HeartRateButton(face, spoken: "124 beats per minute", isOn: false) { }
        HeartRateButton(face, spoken: "124 beats per minute", isOn: true) { }
        HeartRateButton(.missing, spoken: "not available", isOn: false) { }
    }
    .padding()
    .background(Color.pp(.background))
}
#endif
