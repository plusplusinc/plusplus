// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// The Calendar card in Routine's sheet, from plain values.
@MainActor
@Suite("The Calendar card, drawn")
struct CalendarCardSnapshotTests {
    /// The color the app makes its calendar in, `CalendarColor.made`.
    private static let green = Color.Resolved(red: 0x46 / 255, green: 0xD1 / 255, blue: 0x7C / 255)

    @Test("Off, on and saved, not saved, and with access refused")
    func cards() {
        let cards = VStack(spacing: Spacing.sm) {
            CalendarCard(isOn: .constant(false), detail: nil)
            CalendarCard(
                isOn: .constant(true),
                detail: .saved(name: "PlusPlus", color: Self.green) { },
            )
            CalendarCard(isOn: .constant(true), detail: .failed { })
            CalendarCard(isOn: .constant(false), detail: .refused { })
        }
        .padding(Spacing.md)
        .sheetGround()
        assertThemedSnapshots(of: cards, width: 390, includingLight: true)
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
    func tint(look: Drawn, contrast: ColorSchemeContrast) {
        var environment = EnvironmentValues()
        environment.colorScheme = look == .light ? .light : .dark
        environment.isVoid = look == .void
        environment.isOnSheet = true
        environment._colorSchemeContrast = contrast
        let pill = Color.pp(.pillOnSurface).resolve(in: environment)
        let steps: [Float] = [0, 0.25, 0.5, 0.75, 1]
        var kept = 0
        for red in steps {
            for green in steps {
                for blue in steps {
                    let color = Color.Resolved(red: red, green: green, blue: blue)
                    let drawn = ReadableTint(color: color).resolve(in: environment)
                    #expect(wcagContrast(drawn, pill) >= 2.99)
                    kept += drawn == color ? 1 : 0
                }
            }
        }
        #expect(kept > 0)
    }
}

#endif
