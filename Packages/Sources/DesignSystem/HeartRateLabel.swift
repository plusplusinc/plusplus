import SwiftUI

/// The heart rate beside a workout's time in the bar, as the Watch's pages show it: a small red
/// heart and the number, plain text, as there is nothing to tap. With no number it shows
/// nothing, not an empty heart, in the same room: three digits', the heart at its leading
/// edge, so neither a reading coming or going nor a digit more moves anything. The heart beats
/// at the rate (`HeartBeat`).
///
/// VoiceOver reads "Heart rate, 124 beats per minute", and with none, nothing.
public struct HeartRateLabel: View {
    private let beats: String?
    private let rate: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `beats` is the number as it reads, and `rate` the same, for the heart to beat at.
    public init(_ beats: String?, rate: Int? = nil) {
        self.beats = beats
        self.rate = rate
    }

    public var body: some View {
        ZStack(alignment: .leading) {
            // As wide as any three digits, SF Mono's being one width.
            row("000", rate: nil).hidden()
            if let beats {
                row(beats, rate: rate)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Heart rate, \(beats) beats per minute")
                    .transition(.opacity)
            }
        }
        .animation(.fade, value: beats)
        .fixedSize()
    }

    private func row(_ beats: String, rate: Int?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
            Image(systemName: "heart.fill")
                .imageScale(.small)
                .foregroundStyle(.red)
                .beats(at: rate)
            Text(beats)
                .foregroundStyle(.pp(.textPrimary))
                .rollsCharacters(on: beats, reduceMotion: reduceMotion)
        }
        .font(.ppHeartRate)
        .lineLimit(1)
    }
}

#Preview {
    VStack(alignment: .leading, spacing: Spacing.md) {
        ForEach(["124", "68", nil], id: \.self) { beats in
            HStack {
                HeartRateLabel(beats, rate: beats.flatMap(Int.init))
                WorkoutTimeLabel("04:12", isPaused: false)
            }
        }
    }
    .padding()
    .background(Color.pp(.background))
}
