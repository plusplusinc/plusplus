// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// Settings' Calendar sync row, open, from plain values.
@MainActor
@Suite("Calendar sync in Settings, drawn")
struct CalendarOptionsSnapshotTests {
    /// The color the app makes its calendar in, `CalendarColor.made`.
    private static let green = Color.Resolved(red: 0x46 / 255, green: 0xD1 / 255, blue: 0x7C / 255)

    /// On, a name too long for its half hour makes its block taller, not cut. Off, the event and
    /// the button are as they were but dimmed, at the same height.
    @Test("On, and off with everything in place and dimmed")
    func onAndOff() throws {
        let next = try event("Upper body push with the long warm-up, then accessories", minutes: 30)
        let rows = VStack(spacing: Spacing.sm) {
            row(isOn: true, workouts(next, areSaved: true) { })
            row(isOn: false, workouts(next, areSaved: false) { })
        }
        assertThemedSnapshots(of: onSheet(rows), width: 390, includingLight: true)
    }

    /// The first has the event alone, as on a phone with Calendar deleted.
    @Test("With no Calendar to open, not saved, access refused, and no workout coming")
    func otherStates() throws {
        let legs = try event("Legs", minutes: 75)
        let rows = VStack(spacing: Spacing.sm) {
            row(isOn: true, workouts(legs, areSaved: true, open: nil))
            row(isOn: true, .failed { })
            row(isOn: false, isRefused: true, .refused { })
            row(isOn: true, nil)
        }
        assertThemedSnapshots(of: onSheet(rows), width: 375, includingLight: true)
    }

    /// A quarter past six by the phone's own clock, which the hours are read by.
    private func event(_ name: String, minutes: Int) throws -> EventPicture {
        let day = DateComponents(year: 2026, month: 12, day: 31, hour: 6, minute: 15)
        let start = try #require(Calendar.current.date(from: day))
        return EventPicture(
            name: name,
            start: start,
            end: start.addingTimeInterval(Double(minutes * 60)),
            color: Self.green,
        )
    }

    private func workouts(
        _ next: EventPicture,
        areSaved: Bool,
        open: (() -> Void)?,
    ) -> CalendarOptions.Detail {
        .workouts(
            next: next,
            calendar: "PlusPlus",
            color: Self.green,
            areSaved: areSaved,
            open: open,
        )
    }

    /// Refused, it has no switch.
    private func row(
        isOn: Bool,
        isRefused: Bool = false,
        _ detail: CalendarOptions.Detail?,
    ) -> some View {
        SettingRow(
            "Calendar sync",
            value: isOn ? "On" : "Off",
            isOff: !isOn,
            isOn: isRefused ? nil : .constant(isOn),
            isOpen: true,
        ) { } content: { CalendarOptions(detail) }
    }

    private func onSheet(_ content: some View) -> some View {
        content
            .environment(\.locale, Locale(identifier: "en_US"))
            .padding(Spacing.md)
            .sheetGround()
    }

    enum Drawn: CaseIterable {
        case light
        case dark
        case void
    }

    @Test(
        "A calendar's color shows on the button only where it reads, else its words' color",
        arguments: Drawn.allCases, [ColorSchemeContrast.standard, .increased],
    )
    func symbolTint(look: Drawn, contrast: ColorSchemeContrast) {
        reads(on: .pillOnSurface, tinted: 0, by: 3, look, contrast)
    }

    /// The name on the event's block, which has some of the same color in it.
    @Test(
        "A calendar's color shows in the event's name only where it reads, else the words' color",
        arguments: Drawn.allCases, [ColorSchemeContrast.standard, .increased],
    )
    func nameTint(look: Drawn, contrast: ColorSchemeContrast) {
        reads(on: .background, tinted: EventPicture.tint, by: 4.5, look, contrast)
    }

    private func reads(
        on ground: ColorToken,
        tinted: Double,
        by ratio: Double,
        _ look: Drawn,
        _ contrast: ColorSchemeContrast,
    ) {
        var environment = EnvironmentValues()
        environment.colorScheme = look == .light ? .light : .dark
        environment.isVoid = look == .void
        environment.isOnSheet = true
        environment._colorSchemeContrast = contrast
        let bare = Color.pp(ground).resolve(in: environment)
        let steps: [Float] = [0, 0.25, 0.5, 0.75, 1]
        var kept = 0
        for red in steps {
            for green in steps {
                for blue in steps {
                    let color = Color.Resolved(red: red, green: green, blue: blue)
                    let drawn = ReadableTint(color: color, on: ground, tinted: tinted, by: ratio)
                        .resolve(in: environment)
                    let under = mixed(color, into: bare, by: Float(tinted))
                    #expect(wcagContrast(drawn, under) >= ratio - 0.01)
                    kept += drawn == color ? 1 : 0
                }
            }
        }
        #expect(kept > 0)
    }

    private func mixed(
        _ color: Color.Resolved,
        into ground: Color.Resolved,
        by share: Float,
    ) -> Color.Resolved {
        Color.Resolved(
            red: ground.red + (color.red - ground.red) * share,
            green: ground.green + (color.green - ground.green) * share,
            blue: ground.blue + (color.blue - ground.blue) * share,
        )
    }
}

#endif
