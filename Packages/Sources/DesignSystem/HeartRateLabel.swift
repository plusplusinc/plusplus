import SwiftUI

/// What the heart rate button shows.
public nonisolated enum HeartRateFace: Equatable, Sendable {
    /// Looking for one: a gray outlined heart, and three gray dots lighting in turn, as on the
    /// Watch (`HeartMark`, `WaitingDots`).
    case looking
    /// The number as it reads, and the beats a minute its heart beats at.
    case reading(String, rate: Int)
    /// No reading any more: a filled gray heart, still, and "--".
    case stopped
    /// None is coming: a crossed-out gray heart alone.
    case missing
    /// It takes setting up: an outlined red heart alone.
    case notSetUp

    /// How many characters wide what is beside the heart is; nil for a heart alone.
    fileprivate var characters: Int? {
        self == .looking ? WaitingRoom.digits.count : words?.count
    }

    /// The number, or what is written in its place.
    fileprivate var words: String? {
        switch self {
        case let .reading(words, _): words
        case .stopped: "--"
        case .looking, .missing, .notSetUp: nil
        }
    }

    /// The same but for the number, which rolls rather than fades.
    fileprivate var kind: Int {
        switch self {
        case .looking: 0
        case .reading: 1
        case .stopped: 2
        case .missing: 3
        case .notSetUp: 4
        }
    }
}

/// The heart rate in a workout's bar: a small red heart and the number, as large as the time's, or
/// what stands for it (`HeartRateFace`). They are centered in room for three digits, so the glass
/// around them never changes size; as the digits change in number, from 99 to 100, the heart
/// slides over with them, and with Reduce Motion the two crossfade. One face fades to another; as
/// the first number comes, the heart's outline fades to the filled one in its place, and the
/// number comes in where the dots were (`arrivesAfterHeart`). The heart beats at the rate
/// (`HeartBeat`). What VoiceOver reads is the button's (`HeartRateButton`).
public struct HeartRateLabel: View {
    private let face: HeartRateFace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How fast the dot on the card's graph pulses while looking, slower than any heart rate it
    /// could be read as.
    public static let lookingPace = 40

    public init(_ face: HeartRateFace) {
        self.face = face
    }

    public var body: some View {
        ZStack {
            // As wide as any three digits, SF Mono's being one width.
            row { number("000") }
                .hidden()
            if let characters = face.characters {
                row { besideHeart }
                    // Another view for another width, which crossfades where it stands.
                    .id(reduceMotion ? characters : 0)
                    .transition(.opacity)
            } else {
                Image(systemName: face == .missing ? "heart.slash" : "heart")
                    .foregroundStyle(.pp(face == .missing ? .textSecondary : .heartRate))
                    .transition(.opacity)
            }
        }
        .font(.ppWorkoutTime)
        .animation(reduceMotion ? .fade : .tapChange, value: face.characters)
        .animation(.fade, value: face.kind)
        .fixedSize()
    }

    private func row(@ViewBuilder _ trailing: () -> some View) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
            heart
            trailing()
        }
        .lineLimit(1)
    }

    private var heart: some View {
        HeartMark(
            isFilled: face != .looking,
            fill: .pp(face == .stopped ? .textSecondary : .heartRate),
            rate: rate,
        )
        .imageScale(.small)
    }

    @ViewBuilder private var besideHeart: some View {
        if let words = face.words {
            number(words)
                .transition(.arrivesAfterHeart)
        } else {
            WaitingDots(beside: heart)
                .transition(.opacity)
        }
    }

    private func number(_ words: String) -> some View {
        Text(words)
            .foregroundStyle(.pp(rate == nil ? .textSecondary : .textPrimary))
            .rollsCharacters(on: words, reduceMotion: reduceMotion)
    }

    private var rate: Int? {
        if case let .reading(_, rate) = face {
            rate
        } else {
            nil
        }
    }
}

#Preview {
    VStack(alignment: .leading, spacing: Spacing.md) {
        let faces: [HeartRateFace] = [
            .looking, .reading("124", rate: 124), .reading("68", rate: 68), .stopped, .missing,
            .notSetUp,
        ]
        ForEach(faces, id: \.self.kind) { face in
            HStack {
                HeartRateLabel(face)
                WorkoutTimeLabel("04:12", isPaused: false)
            }
        }
    }
    .padding()
    .background(Color.pp(.background))
}
