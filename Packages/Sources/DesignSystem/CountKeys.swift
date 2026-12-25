import SwiftUI

/// A count's keys at the bottom, in the key's place, a timed set's and a rest's alike: a wide
/// key, gray as a secondary key, filling with the done purple from its leading edge as the count
/// runs (`KeyFill`, `PrimaryKeyButtonStyle.countKey(filling:)`), and +15 s beside it in the same
/// quieter look, laid out as one key to the bar (`KeyPair`). On a timed set the wide key is "Log
/// early"; in a rest, "Skip rest". While the bar has them out in a swap, a tap does nothing.
/// VoiceOver reads the wide key with the count as its value (`Spoken`), updated as each second
/// goes, and +15 s as "Plus 15 seconds".
public struct CountKeys: View {
    /// What VoiceOver reads as the wide key's value.
    public enum Spoken: Sendable {
        /// "12 of 30 seconds done": what a tap on "Log early" logs.
        case done
        /// "35 seconds left": what a tap on "Skip rest" skips.
        case left
    }

    let text: String
    let filling: KeyFill
    let spoken: Spoken
    let isOut: Bool
    let onKey: () -> Void
    let onExtend: () -> Void

    @Environment(\.locale) private var locale

    public init(
        text: String,
        filling: KeyFill,
        spoken: Spoken = .done,
        isOut: Bool = false,
        onKey: @escaping () -> Void,
        onExtend: @escaping () -> Void,
    ) {
        self.text = text
        self.filling = filling
        self.spoken = spoken
        self.isOut = isOut
        self.onKey = onKey
        self.onExtend = onExtend
    }

    public var body: some View {
        KeyPair(narrowEdge: .trailing) {
            Button {
                if !isOut {
                    onExtend()
                }
            } label: {
                Text(AttributedString.monoNumbers("+15 s", font: .ppPrimaryKeyNumber))
            }
            .accessibilityLabel("Plus 15 seconds")
            .voiceControlNames(
                String(localized: "15 seconds"),
                String(localized: "Plus 15 seconds"),
            )
        } wide: {
            // Its value follows the count, on the count's own schedule, for every reader.
            // Redrawn only while VoiceOver ran, it stood at the reading the key came in with for
            // any other, such as Switch Control's speech or automation.
            TimelineView(RestSchedule(
                ends: filling.state.ends,
                isPaused: filling.holds,
            )) { context in
                wideKey(at: context.date)
            }
        }
    }

    /// The wide key, its value the count at `date`.
    private func wideKey(at date: Date) -> some View {
        Button {
            if !isOut {
                onKey()
            }
        } label: {
            Text(verbatim: text)
        }
        .buttonStyle(.countKey(filling: filling))
        .accessibilityIdentifier("workout.key")
        .accessibilityValue(value(at: date) ?? "")
    }

    private func value(at date: Date) -> String? {
        switch spoken {
        case .done: filling.spokenDone(at: date)
        case .left: filling.spokenLeft(at: date, locale: locale)
        }
    }
}

#Preview {
    VStack(spacing: Spacing.lg) {
        CountKeys(
            text: "Log early",
            filling: KeyFill(length: 30, state: .running(ends: .now.addingTimeInterval(20))),
            onKey: { },
            onExtend: { },
        )
        CountKeys(
            text: "Skip rest",
            filling: KeyFill(length: 90, state: .held(left: 40)),
            spoken: .left,
            onKey: { },
            onExtend: { },
        )
    }
    .padding()
    .background(Color.pp(.background))
}
