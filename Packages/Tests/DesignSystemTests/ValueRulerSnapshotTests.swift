// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import DesignSystem
import SwiftUI
import Testing

/// The ruler under an open row's keys, alone and in its row, at a value off the labels so the
/// line's place reads against the ticks either side. At AX5 the labels grow, and so does the
/// room between ticks, so the label under the line is the value's.
@Suite("Value ruler")
struct ValueRulerSnapshotTests {
    private static let width: CGFloat = 390

    /// As the store writes it (`WorkoutExercise.rulerTime`), which this target cannot import.
    private static func timeLabel(_ seconds: Double) -> String {
        guard seconds < 60 || seconds.truncatingRemainder(dividingBy: 60) == 0 else { return "" }
        return Duration.seconds(seconds)
            .formatted(.units(allowed: [.minutes, .seconds], width: .narrow))
    }

    private static func timeRuler(_ seconds: Double, range: ClosedRange<Double>) -> ValueRuler {
        ValueRuler(
            value: seconds,
            range: range,
            tick: 5,
            medium: 15,
            major: 30,
            spacing: 10,
            label: timeLabel,
            onChange: { _ in },
        )
    }

    /// A weight's ruler at 27.5 lb, a tick each 0.5, labeled each 5; a time's at 45 s and a
    /// rest's at 1m 30s, a tick each 5 s, labeled each 30 s. The line sits on the value's tick,
    /// and at AX5 the labels, larger, keep apart.
    @Test("Rulers for a weight, a time, and a rest, the line on each value's tick")
    func rulers() {
        assertThemedSnapshots(
            of: VStack(spacing: Spacing.md) {
                ValueRuler(value: 27.5, range: 5 ... 1000) { _ in }
                Self.timeRuler(45, range: 5 ... 5995)
                Self.timeRuler(90, range: 0 ... 600)
            }
            .background(Color.pp(.surface)),
            width: Self.width,
        )
    }

    private static func row(
        _ label: String,
        value: RowValue,
        spoken: String,
        number: Double,
        ruler: ValueRuler,
        isAutoRest: Bool = false,
        isOpen: Bool = true,
    ) -> some View {
        let auto: Void? = isAutoRest ? () : nil
        return ValueRow(
            label: label,
            note: auto.map { "After each set" },
            value: value,
            number: number,
            tag: auto.map { "Auto" },
            showsTag: isAutoRest,
            spokenValue: spoken,
            isOpen: isOpen,
            canDecrease: true,
            canIncrease: true,
            onToggle: { },
            onStep: { _ in },
            ruler: ruler,
            accessory: auto.map {
                Toggle("Auto", isOn: .constant(true))
                    .font(.ppRowTitle)
                    .foregroundStyle(.pp(.textPrimary))
                    .padding(.trailing, Spacing.xxs)
            },
            footer: auto.map {
                Text("Auto rest follows your reps and the exercise. Heavier sets rest longer.")
            },
        )
    }

    /// Open rows as the exercise sheet shows them: the weight with one decimal, a timed set's
    /// time per side and a rest with both their units, the rest tagged Auto with its switch and
    /// footer. At AX5 the time keeps "1m 0s" on its line, with "per side" whole under it.
    @Test("Open rows with a ruler: weight, time, and rest with Auto")
    func openRows() {
        assertThemedSnapshots(
            of: VStack(spacing: Spacing.sm) {
                Self.row(
                    "Weight",
                    value: "27.5\u{00A0}lb/side",
                    spoken: "27.5 pounds per side",
                    number: 27.5,
                    ruler: ValueRuler(value: 27.5, range: 5 ... 1000) { _ in },
                )
                Self.row(
                    "Time",
                    value: .time(minutes: "1", seconds: "0", words: "per side"),
                    spoken: "1 minute per side",
                    number: 60,
                    ruler: Self.timeRuler(60, range: 5 ... 5995),
                )
                Self.row(
                    "Rest",
                    value: .time(minutes: "1", seconds: "30"),
                    spoken: "1 minute, 30 seconds",
                    number: 90,
                    ruler: Self.timeRuler(90, range: 0 ... 600),
                    isAutoRest: true,
                )
            }
            .padding(Spacing.md)
            .background(Color.pp(.background)),
            width: Self.width,
        )
    }

    /// "Auto" is whole beside a rest narrower than it, and the rest ends where the others do.
    @Test("Closed rests, short and long, with Auto")
    func closedRests() {
        let rests: [(RowValue, Double)] = [
            (.time([], words: "None"), 0),
            (.time([TimePiece(id: "minutes", number: "1", unit: "m")]), 60),
            (.time([TimePiece(id: "minutes", number: "10", unit: "m")]), 600),
            (.time(minutes: "2", seconds: "30"), 150),
        ]
        assertThemedSnapshots(
            of: VStack(spacing: Spacing.sm) {
                ForEach(rests, id: \.1) { value, seconds in
                    Self.row(
                        "Rest",
                        value: value,
                        spoken: "\(seconds) seconds",
                        number: seconds,
                        ruler: Self.timeRuler(seconds, range: 0 ... 600),
                        isAutoRest: true,
                        isOpen: false,
                    )
                }
            }
            .padding(Spacing.md)
            .background(Color.pp(.background)),
            width: Self.width,
        )
    }
}

#endif
