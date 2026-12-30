import SwiftUI

/// The heart beside a heart rate, on the phone and the Watch: filled, beating at `rate`
/// (`beats(at:)`), or a gray outline while the first number is waited for (`WaitingDots`), read as
/// "nothing yet". One heart, the fill fading over the outline in its place, so a heart that moves
/// as the number comes moves as one: the symbol's replace draws the old symbol where it was and
/// the new where it goes, two hearts for a frame. Its size is the font's and image scale's around
/// it.
public struct HeartMark: View {
    private let isFilled: Bool
    private let fill: Color
    private let rate: Int?

    public init(isFilled: Bool, fill: Color = .pp(.heartRate), rate: Int? = nil) {
        self.isFilled = isFilled
        self.fill = fill
        self.rate = rate
    }

    public var body: some View {
        ZStack {
            Image(systemName: "heart")
                .foregroundStyle(Color.pp(.textSecondary))
                .opacity(isFilled ? 0 : 1)
            Image(systemName: "heart.fill")
                .foregroundStyle(fill)
                .beats(at: rate)
                .opacity(isFilled ? 1 : 0)
        }
    }
}

/// Three gray dots where a heart rate's number goes, in the room of two of its digits, lighting in
/// turn; all lit and still with Reduce Motion and where hearts don't beat (`heartsBeat`). They
/// are centered on the heart beside them, not on the digits' baseline, which is low beside it.
/// The effect is the dots' own, so it redraws nothing around them.
public struct WaitingDots<Heart: View>: View {
    private let heart: Heart
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.heartsBeat) private var heartsBeat

    /// In the number's font; `heart` is the one beside it, on its baseline, in its own font and
    /// scale: a hidden copy says where its middle is.
    public init(beside heart: Heart) {
        self.heart = heart
    }

    public var body: some View {
        Text(verbatim: WaitingRoom.digits)
            .hidden()
            .overlay(alignment: Alignment(horizontal: .center, vertical: .lastTextBaseline)) {
                heart
                    .hidden()
                    .frame(maxWidth: .infinity)
                    .overlay {
                        Image(systemName: "ellipsis")
                            .resizable()
                            .scaledToFit()
                            .padding(.horizontal, 1)
                            .foregroundStyle(Color.pp(.textSecondary))
                            .symbolEffect(
                                .variableColor.iterative,
                                isActive: heartsBeat && !reduceMotion,
                            )
                    }
            }
    }
}

/// The room `WaitingDots` take: as wide as these digits.
public nonisolated enum WaitingRoom {
    public static let digits = "00"
}

extension AnyTransition {
    /// A heart rate's number coming in once the heart has mostly gone by where it moves aside
    /// for a number wider than the dots, as a rest's swap hands off; going with the swap.
    public static let arrivesAfterHeart = AnyTransition.asymmetric(
        insertion: .opacity.animation(
            SetMotion.restSwap.delay(SetMotion.roll * SetMotion.restHandOff),
        ),
        removal: .opacity,
    )
}

#Preview {
    let faces: [(isFilled: Bool, rate: Int?)] = [(false, nil), (true, 124)]
    VStack(alignment: .leading, spacing: Spacing.md) {
        ForEach(faces, id: \.isFilled) { face in
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                let heart = HeartMark(isFilled: face.isFilled, rate: face.rate)
                    .imageScale(.small)
                heart
                if let rate = face.rate {
                    Text(verbatim: "\(rate)")
                } else {
                    WaitingDots(beside: heart)
                }
            }
        }
    }
    .font(.ppWorkoutTime)
    .padding()
    .background(Color.pp(.background))
}
