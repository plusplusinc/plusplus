#if os(iOS)
import SwiftUI

/// The heart rate in a workout's bar, in glass of its own as tall as the time key's: the heart
/// and the number (`HeartRateLabel`). A tap shows or hides the graph in a popover from it;
/// while it shows, the button is filled brighter.
public struct HeartRateButton: View {
    private let beats: String?
    private let rate: Int?
    private let isOn: Bool
    private let action: () -> Void

    /// `beats` is the number as it reads, nil for a reading too old to show, and `rate` what its
    /// heart beats at.
    public init(
        _ beats: String?,
        rate: Int? = nil,
        isOn: Bool,
        action: @escaping () -> Void,
    ) {
        self.beats = beats
        self.rate = rate
        self.isOn = isOn
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HeartRateLabel(beats, rate: rate)
        }
        .buttonStyle(Glass(isOn: isOn))
        .accessibilityLabel(
            beats.map { "Heart rate, \($0) beats per minute" } ?? "Heart rate, no reading now",
        )
        .accessibilityValue(isOn ? "Graph shown" : "Graph hidden")
        .accessibilityHint("Shows or hides the graph.")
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
        HeartRateButton("124", rate: 124, isOn: false) { }
        HeartRateButton("124", rate: 124, isOn: true) { }
        HeartRateButton(nil, isOn: false) { }
    }
    .padding()
    .background(Color.pp(.background))
}
#endif
