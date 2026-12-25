import SwiftUI
import Testing
@testable import ColorTokens
@testable import DesignSystem

/// With Increase Contrast on, every color that carries words reads at WCAG 2's 4.5:1 on each
/// ground it is drawn on, and every mark that means something at 3:1, in every look. With it
/// off some are fainter by choice, so `TextContrastTests` and `RailContrastTests` hold those.
@Suite("Increase Contrast")
nonisolated struct IncreaseContrastTests {
    typealias Look = TextContrastTests.Look

    static let looks = TextContrastTests.looks.map { look in
        var look = look
        look.contrast = .increased
        return look
    }

    /// Each color of words, and the grounds under it.
    private static let words: [(ColorToken, on: [ColorToken])] = [
        (.textPrimary, [.background, .surface, .surfaceRaised, .well, .pill, .pillOnSurface]),
        (.textSecondary, [.background, .surface, .surfaceRaised, .well, .pill, .selectionFill]),
        (.textQuiet, [.background, .surface, .well]),
        (.textTertiary, [.background, .surface, .well]),
        (.accentThin, [.background, .surface, .well, .pill]),
        (.done, [.background, .well, .pill]),
        (.less, [.background, .well]),
        (.onPrimaryKey, [.primaryKey, .done]),
        (.onAccent, [.accent]),
        (.background, [.textPrimary, .done]),
    ]

    /// Each mark, and what it has to stand off: the title's `_`, the picked part of a choice, the
    /// outline of the drawer's place, and a bar's fill on its track. The rail's own marks are
    /// `RailContrastTests`'.
    @MainActor private static func marks(in look: Look) -> [(ColorToken, on: [ColorToken])] {
        [
            (.borderStrong, [.background]),
            (.pillOnSurface, [.background]),
            (.rail, [.background]),
            (.done, [.toDo, .faintBar(in: look.scheme)]),
        ]
    }

    @Test("Words read at 4.5:1 on every ground, and marks at 3:1", arguments: looks)
    @MainActor func ratiosHold(look: Look) {
        for (pairs, least) in [(Self.words, 4.5), (Self.marks(in: look), 3)] {
            for (drawn, grounds) in pairs {
                for ground in grounds {
                    let ratio = wcagContrast(look.color(drawn), look.color(ground))
                    #expect(
                        ratio >= least,
                        """
                        \(look.name): \(drawn) on \(ground) is \
                        \(String(format: "%.2f", ratio)):1, under \(least):1
                        """,
                    )
                }
            }
        }
    }
}
