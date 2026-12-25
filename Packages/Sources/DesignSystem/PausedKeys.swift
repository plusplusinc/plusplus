import SwiftUI

/// A paused workout's keys at the bottom, in the key's place: End, narrow and gray, on the left,
/// and beside it the wide light key, "Continue", or "Finish workout" once every set is logged. The
/// pair is laid out as a count's keys are, mirrored (`KeyPair`). While the bar has them out in a
/// swap, a tap on either does nothing. VoiceOver reads "End workout", then the wide key as
/// `spoken`.
public struct PausedKeys: View {
    let text: String
    let spoken: String
    let isOut: Bool
    let onEnd: () -> Void
    let onKey: () -> Void

    public init(
        text: String,
        spoken: String,
        isOut: Bool = false,
        onEnd: @escaping () -> Void,
        onKey: @escaping () -> Void,
    ) {
        self.text = text
        self.spoken = spoken
        self.isOut = isOut
        self.onEnd = onEnd
        self.onKey = onKey
    }

    public var body: some View {
        KeyPair(narrowEdge: .leading) {
            Button("End") {
                if !isOut {
                    onEnd()
                }
            }
            .accessibilityLabel("End workout")
            .voiceControlNames(String(localized: "End"), String(localized: "End workout"))
        } wide: {
            Button {
                if !isOut {
                    onKey()
                }
            } label: {
                // A word alone shrinks at the largest text sizes, where beside End it broke
                // within itself, "Contin-ue"; two still wrap.
                Text(verbatim: text)
                    .lineLimit(text.contains(" ") ? nil : 1)
                    .minimumScaleFactor(0.5)
            }
            .buttonStyle(.primaryKey)
            .accessibilityLabel(spoken)
            .voiceControlNames(text, spoken)
            .accessibilityIdentifier("workout.key")
        }
    }
}

#Preview {
    VStack(spacing: Spacing.lg) {
        PausedKeys(text: "Continue", spoken: "Continue workout", onEnd: { }, onKey: { })
        PausedKeys(text: "Finish workout", spoken: "Finish workout", onEnd: { }, onKey: { })
    }
    .padding()
    .background(Color.pp(.background))
}
