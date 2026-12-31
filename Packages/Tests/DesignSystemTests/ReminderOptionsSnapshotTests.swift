// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// Settings' Reminders row, open, from plain values. What the picture says is `ReminderTests`' and
/// `WorkoutRemindersTests`', and the ruler alone is `ValueRulerSnapshotTests`'.
@Suite("Reminders in Settings, drawn")
struct ReminderOptionsSnapshotTests {
    /// On, a long name goes onto a second line before it is cut. Off, all under the switch, and the
    /// time beside it, is as it was but dimmed, at the same height. At AX5 the day and time go
    /// under the name, and the switch stands on the value's line.
    @Test("On, and off with everything in place and dimmed")
    func onAndOff() {
        let next = ReminderPicture(
            title: "Workout at 6:00\u{A0}AM",
            name: "Upper body push with the long warm-up, then accessories",
            time: "Thu 5:50\u{A0}AM",
        )
        let rows = VStack(spacing: Spacing.sm) {
            row(10, next: next, isOn: true)
            row(10, next: next, isOn: false)
        }
        assertThemedSnapshots(of: onSheet(rows), width: 390, includingLight: true)
    }

    /// At 0 the row says so in words, and − is dimmed. On the narrowest iPhone.
    @Test("At start time with no workout coming, so no picture; and with notifications refused")
    func noneComingAndRefused() {
        let rows = VStack(spacing: Spacing.sm) {
            row(0, next: nil, isOn: true)
            row(10, next: nil, isOn: false, isRefused: true)
        }
        assertThemedSnapshots(of: onSheet(rows), width: 375, includingLight: true)
    }

    private func row(
        _ minutes: Int,
        next: ReminderPicture?,
        isOn: Bool,
        isRefused: Bool = false,
    ) -> some View {
        let lead = minutes == 0 ? "At start time" : "\(minutes) min before"
        return SettingRow(
            "Reminders",
            value: isOn ? lead : "Off",
            dial: isRefused ? nil : (lead, Double(minutes)),
            isOff: !isOn,
            isOn: isRefused ? nil : .constant(isOn),
            isOpen: true,
        ) { } content: {
            ReminderOptions(
                next: next,
                isOn: isOn,
                isOpen: true,
                minutes: minutes,
                // As the app's is (`ValueRuler.minutes`), which this target cannot import.
                ruler: ValueRuler(
                    value: Double(minutes),
                    range: 0 ... 60,
                    tick: 1,
                    medium: 5,
                    major: 10,
                    spacing: 10,
                ) { _ in },
                canDecrease: minutes > 0,
                canIncrease: minutes < 60,
                onStep: { _ in },
                isRefused: isRefused,
                openSettings: { },
            )
        }
    }

    private func onSheet(_ content: some View) -> some View {
        content.padding(Spacing.md).sheetGround()
    }
}

#endif
