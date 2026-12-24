import SwiftUI

/// The heart rate in a workout's bar: a small red heart and the number, as large as the time's.
/// With no number, the last reading being too old, the heart is gray and still beside "--", in
/// the same room: three digits', the heart at its leading edge, so neither a reading coming or
/// going nor a digit more moves anything. The heart beats at the rate (`HeartBeat`). What
/// VoiceOver reads is the button's (`HeartRateButton`).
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
            row(beats ?? "--", rate: rate)
        }
        .animation(.fade, value: beats == nil)
        .fixedSize()
    }

    private func row(_ words: String, rate: Int?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
            Image(systemName: "heart.fill")
                .imageScale(.small)
                .foregroundStyle(
                    beats == nil ? AnyShapeStyle(.pp(.textSecondary)) :
                        AnyShapeStyle(.red),
                )
                .beats(at: rate)
            Text(words)
                .foregroundStyle(.pp(beats == nil ? .textSecondary : .textPrimary))
                .rollsCharacters(on: words, reduceMotion: reduceMotion)
        }
        .font(.ppWorkoutTime)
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
