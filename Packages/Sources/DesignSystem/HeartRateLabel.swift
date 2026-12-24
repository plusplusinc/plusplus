import SwiftUI

/// What the heart rate button shows.
public nonisolated enum HeartRateFace: Equatable, Sendable {
    /// Looking for one: a dim red heart pulsing softly, and "--".
    case looking
    /// The number as it reads, and the beats a minute its heart beats at.
    case reading(String, rate: Int)
    /// No reading any more: a gray heart, still, and "--".
    case stopped
    /// None is coming: a crossed-out gray heart alone.
    case missing
    /// It takes setting up: an outlined red heart alone.
    case notSetUp

    var words: String? {
        switch self {
        case .looking, .stopped: "--"
        case let .reading(words, _): words
        case .missing, .notSetUp: nil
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
/// slides over with them, and with Reduce Motion the two crossfade. One face fades to another. The
/// heart beats at the rate (`HeartBeat`). What VoiceOver reads is the button's
/// (`HeartRateButton`).
public struct HeartRateLabel: View {
    private let face: HeartRateFace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How fast the heart pulses while looking, slower than any heart rate it could be read as.
    public static let lookingPace = 40
    /// How bright it is then.
    static let lookingLight = 0.6

    public init(_ face: HeartRateFace) {
        self.face = face
    }

    public var body: some View {
        ZStack {
            // As wide as any three digits, SF Mono's being one width.
            row("000").hidden()
            if let words = face.words {
                row(words)
                    // Another view for another width, which crossfades where it stands.
                    .id(reduceMotion ? words.count : 0)
                    .transition(.opacity)
            } else {
                Image(systemName: face == .missing ? "heart.slash" : "heart")
                    .foregroundStyle(
                        face == .missing ? AnyShapeStyle(.pp(.textSecondary)) : AnyShapeStyle(.red),
                    )
                    .transition(.opacity)
            }
        }
        .font(.ppWorkoutTime)
        .animation(reduceMotion ? .fade : .tapChange, value: face.words?.count)
        .animation(.fade, value: face.kind)
        .fixedSize()
    }

    private func row(_ words: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
            Image(systemName: "heart.fill")
                .imageScale(.small)
                .foregroundStyle(
                    face == .stopped ? AnyShapeStyle(.pp(.textSecondary)) : AnyShapeStyle(.red),
                )
                .beats(at: rate)
                .opacity(face == .looking ? Self.lookingLight : 1)
            Text(words)
                .foregroundStyle(.pp(
                    rate == nil || face == .looking
                        ? .textSecondary : .textPrimary,
                ))
                .rollsCharacters(on: words, reduceMotion: reduceMotion)
        }
        .lineLimit(1)
    }

    private var rate: Int? {
        switch face {
        case .looking: Self.lookingPace
        case let .reading(_, rate): rate
        case .stopped, .missing, .notSetUp: nil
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
