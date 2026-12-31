// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// Settings' rows on the sheet's ground: what each is set to while closed, one open, and Apple
/// Health's, open in each of its states. What Reminders, Calendar sync, and Appearance open to is
/// `ReminderOptionsSnapshotTests`', `CalendarOptionsSnapshotTests`', and
/// `AppearancePictureSnapshotTests`'.
@Suite("Setting row snapshots")
struct SettingRowSnapshotTests {
    private static let stops = "then Privacy\u{A0}›\u{A0}Apps\u{A0}›\u{A0}PlusPlus"

    /// On the narrowest iPhone, where a value has the least room. A time's number is in SF Mono;
    /// off is gray. At AX5 a value that won't fit beside its name goes under it.
    @Test("Closed, off in gray and the rest not; and one open, the same gap between them all")
    func rows() {
        let view = VStack(spacing: Spacing.sm) {
            closed("Calendar sync", "Off", isOff: true)
            closed("Reminders", "10 min before", dial: 10)
            closed("Reminders", "At start time", dial: 0)
            closed("Appearance", "Automatic")
            SettingRow("Weight", value: "Pounds", isOpen: true) { } content: {
                StackingChoice(
                    label: "Weight",
                    choices: [(0, "Pounds"), (1, "Kilograms")],
                    selection: .constant(0),
                )
                .padding([.horizontal, .bottom], Spacing.sm)
            }
        }
        assertThemedSnapshots(of: onSheet(view), width: 375, includingLight: true)
    }

    /// Never asked, a green button; on, a neutral one, which its green heart keeps from reading as
    /// disabled; off after a Don't Allow, green, with no heart; and the line alone where the Health
    /// app can't be opened. At AX5 the line's no-break spaces must still wrap inside the row.
    @Test("Apple Health never asked, on, off, and off with no way to open it")
    func healthStates() {
        let path = "Tap your picture,\u{A0}\(Self.stops)"
        let view = VStack(spacing: Spacing.sm) {
            health(.button("Sync to Apple Health") { }, isOn: false)
            health(leaving("Manage in Apple Health", path), isOn: true)
            health(leaving("Enable in Apple Health", path), isOn: false)
            health(
                .directions("In Apple Health, tap your picture,\u{A0}\(Self.stops)"),
                isOn: false,
            )
        }
        assertThemedSnapshots(of: onSheet(view), width: 390, includingLight: true)
    }

    private func leaving(_ title: String, _ note: String) -> SettingChange.Way {
        .button(title, symbol: "heart.fill", opens: "Apple Health", note: note) { }
    }

    private func health(_ way: SettingChange.Way, isOn: Bool) -> some View {
        SettingRow(
            "Apple Health",
            value: isOn ? "On" : "Off",
            isOff: !isOn,
            isOpen: true,
        ) { } content: { SettingChange(way, isOn: isOn) }
    }

    private func closed(
        _ title: String,
        _ value: String,
        dial: Double? = nil,
        isOff: Bool = false,
    ) -> some View {
        SettingRow(
            title,
            value: value,
            dial: dial.map { (value, $0) },
            isOff: isOff,
            isOpen: false,
        ) { } content: { Text(verbatim: "Closed") }
    }

    private func onSheet(_ content: some View) -> some View {
        content.padding(Spacing.md).sheetGround()
    }
}

#endif
