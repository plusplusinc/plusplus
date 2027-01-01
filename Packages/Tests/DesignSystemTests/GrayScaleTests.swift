import SwiftUI
import Testing
@testable import ColorTokens

/// The app draws in seven grays a look, the steps of `GrayScale`. A token can still come by a gray
/// of its own, a shade from one of them, which every snapshot re-recorded in good faith would
/// keep: dark once had eleven.
@Suite("Gray scale")
nonisolated struct GrayScaleTests {
    /// The text and light keys, near white in dark and near black in light, past the scale's end.
    private static let inks: Set<ColorToken> = [.textPrimary, .barTitle, .primaryKey]

    /// Every gray `look` may draw: its steps, light's few more, and black.
    private static func allowed(in look: TextContrastTests.Look) -> Set<Color.Resolved> {
        let scales: [GrayScale] = switch (look.scheme, look.isVoid, look.onSheet) {
        case (.light, _, _): [.light, .lightIncreased]
        case (_, false, _): [.dark, .darkIncreased]
        case (_, true, false): [.void, .voidIncreased]
        case (_, true, true): [.voidSheet, .voidSheetIncreased]
        }
        let more = look.scheme == .light ? scales.flatMap(\.own.values) : []
        let hexes = scales.flatMap(\.steps.values) + more + [0x000000]
        return Set(hexes.map { RGB($0).resolved() })
    }

    /// Whether a color is a gray, however warm: the app's palest color is twice as far from one as
    /// this, and its warmest gray less than half.
    private static func isGray(_ color: Color.Resolved) -> Bool {
        let parts = [color.red, color.green, color.blue]
        return (parts.max() ?? 0) - (parts.min() ?? 0) < 0.1
    }

    @Test(
        "Every gray a token draws is a step of its look's scale",
        arguments: TextContrastTests.looks + IncreaseContrastTests.looks,
    )
    func graysAreSteps(look: TextContrastTests.Look) {
        let allowed = Self.allowed(in: look)
        for token in ColorToken.allCases where !Self.inks.contains(token) {
            let color = look.color(token)
            // The dim and the shadow are laid over what is there, and no gray themselves.
            guard color.opacity == 1, Self.isGray(color) else { continue }
            #expect(
                allowed.contains(color),
                """
                \(look.name): \(token) draws a gray of its own, \(color). Pick one of the seven \
                steps for it in ColorToken.gray(_:), or change the scale itself in GrayScale.
                """,
            )
        }
    }

    /// A set to do, the rail, and the quiet marks share one gray, drawn on the screen, in a held
    /// superset's region, and on the held row itself.
    @Test("In dark, the marks' gray keeps 3:1 on the ground, a card, and a control")
    func marksHold() {
        for look in TextContrastTests.looks where look.scheme == .dark {
            for ground in [ColorToken.background, .surface, .surfaceRaised] {
                let ratio = wcagContrast(look.color(.toDo), look.color(ground))
                #expect(ratio >= 3, "\(look.name): on \(ground), \(ratio):1")
            }
        }
    }
}
