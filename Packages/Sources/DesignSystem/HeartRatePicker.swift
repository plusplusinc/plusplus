import SwiftUI

/// What the two heart rate charts share, a finished workout's (`HeartRateChart`) and a running
/// one's (`LiveHeartRateChart`): a heading over a plot whose sets a finger picks.
///
/// A finger on the plot picks the set nearest it as it comes down and as it moves sideways, with
/// a tick from one to the next, and the set stays picked once it lifts. VoiceOver reads heading
/// and plot as one element and steps through the sets with a swipe up or down.
struct HeartRatePicker<Plot: View>: View {
    let heading: HeartRateHeading
    /// VoiceOver's label, and what it reads until it steps to a set.
    let spoken: String
    let restingValue: String
    /// Hears each set a finger or VoiceOver comes to, and nil where a touch turned out to be a
    /// scroll.
    let onPick: (HeartRateTrace.Mark?) -> Void
    /// Hears a finger coming down on the plot, and lifting.
    let onTouch: (Bool) -> Void
    @ViewBuilder let plot: (HeartRatePickerDrawn) -> Plot

    @State private var isTouched = false
    /// How wide three digits are, and how high one is with a little room.
    @ScaledMetric(relativeTo: .caption) private var digits: CGFloat = 24
    @ScaledMetric(relativeTo: .caption) private var digit: CGFloat = 12

    private var marks: [HeartRateTrace.Mark] { heading.marks }
    private var picked: HeartRateTrace.Mark? { heading.picked }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            heading
            plot(HeartRatePickerDrawn(isTouched: isTouched, insets: insets, digit: digit))
                .contentShape(.rect)
                .modifier(HeartRateTouch(
                    trailing: insets.trailing,
                    pick: pick,
                    lift: { touch(false) },
                    forget: {
                        onPick(nil)
                        touch(false)
                    },
                ))
        }
        .sensoryFeedback(.picked, trigger: picked?.id) { $1 != nil && isTouched }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityValue(picked?.spoken ?? restingValue)
        .accessibilityHint(marks.isEmpty ? "" : "Swipe up or down to go through the sets.")
        .accessibilityAdjustableAction(step)
    }

    private var insets: EdgeInsets {
        // For a number, or a dot, at the very top or bottom.
        let room = max(Spacing.sm, digit / 2)
        return EdgeInsets(top: room, leading: 0, bottom: room, trailing: digits + Spacing.sm)
    }

    private func pick(_ x: Double) {
        guard let mark = marks.mark(nearest: x) else { return }
        touch(true)
        if picked != mark {
            onPick(mark)
        }
    }

    private func touch(_ isOn: Bool) {
        guard isTouched != isOn else { return }
        isTouched = isOn
        onTouch(isOn)
    }

    private func step(_ direction: AccessibilityAdjustmentDirection) {
        let steps = switch direction {
        case .increment: 1
        case .decrement: -1
        @unknown default: 0
        }
        if let mark = marks.step(steps, from: picked) {
            onPick(mark)
        }
    }
}

/// What a `HeartRatePicker`'s plot is drawn with.
struct HeartRatePickerDrawn {
    /// Whether a finger is on it.
    let isTouched: Bool
    /// Around the line, for the numbers trailing and what stands on its top and bottom.
    let insets: EdgeInsets
    /// How high a digit is, with a little room.
    let digit: CGFloat
}
