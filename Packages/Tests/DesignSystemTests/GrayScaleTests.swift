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

    /// Every gray `look` may draw: its steps, black, and, in light, the few it keeps besides,
    /// whose outline is the keys' ledge in either contrast.
    private static func allowed(in look: TextContrastTests.Look) -> Set<Color.Resolved> {
        let scale = GrayScale.drawn(in: look.environment)
        let more = look.scheme == .light ? Array(GrayScale.light.own.values) : []
        return Set((Gray.allCases.map { scale[$0] } + more + [0x000000]).map { RGB($0).resolved() })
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

    @Test("The dark looks draw their seven steps alone, and light four grays besides")
    func graysBesideTheSteps() {
        for look in TextContrastTests.looks + IncreaseContrastTests.looks {
            let scale = GrayScale.drawn(in: look.environment)
            let more = Set(scale.own.values).subtracting(Gray.allCases.map { scale[$0] })
            #expect(
                more.count <= (look.scheme == .light ? 4 : 0),
                "\(look.name) draws \(more.count) grays beside its steps: pick one of the seven",
            )
        }
    }

    /// The rail and a set to do share their gray, drawn on the held row itself too. On the screen
    /// and a card, `RailContrastTests` and `VoidTests` hold it.
    @Test("In dark, the marks' gray keeps 3:1 on a held row")
    func marksHold() {
        for look in TextContrastTests.looks where look.scheme == .dark {
            let ratio = wcagContrast(look.color(.toDo), look.color(.surfaceRaised))
            #expect(ratio >= 3, "\(look.name): \(ratio):1")
        }
    }
}
