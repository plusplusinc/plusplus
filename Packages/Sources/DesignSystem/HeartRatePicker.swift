import SwiftUI

/// A running workout's heart rate chart (`LiveHeartRateChart`) without its plot: a heading over one
/// whose sets a finger picks.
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

    init(
        heading: HeartRateHeading,
        spoken: String,
        restingValue: String,
        onPick: @escaping (HeartRateTrace.Mark?) -> Void,
        onTouch: @escaping (Bool) -> Void,
        @ViewBuilder plot: @escaping (HeartRatePickerDrawn) -> Plot,
    ) {
        self.heading = heading
        self.spoken = spoken
        self.restingValue = restingValue
        self.onPick = onPick
        self.onTouch = onTouch
        self.plot = plot
    }

    @State private var isTouched = false
    private var room = HeartRateRoom()

    private var marks: [HeartRateTrace.Mark] { heading.marks }
    private var picked: HeartRateTrace.Mark? { heading.picked }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            heading
            plot(HeartRatePickerDrawn(
                isTouched: isTouched,
                insets: room.insets,
                digit: room.digit,
            ))
            .contentShape(.rect)
            .modifier(HeartRateTouch(
                trailing: room.insets.trailing,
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
        if let mark = marks.step(direction, from: picked) {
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
