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
        (.textPrimary, [.background, .surface, .surfaceRaised, .pill, .pillOnSurface]),
        (.textSecondary, [.background, .surface, .surfaceRaised, .pill, .selectionFill]),
        (.textQuiet, [.background, .surface]),
        (.textTertiary, [.background, .surface]),
        (.accentThin, [.background, .surface, .pill]),
        (.done, [.background, .surface, .pill]),
        (.onPrimaryKey, [.primaryKey, .done]),
        (.onAccent, [.accent]),
        (.background, [.textPrimary, .done]),
    ]

    /// Each mark, and what it has to stand off: the title's `_`, a pill on a card, the outlines of
    /// today's square, of the drawer's place, and of a choice's picked part on its track, and a
    /// bar's fill on its track. The rail's own marks are `RailContrastTests`'.
    private static let marks: [(ColorToken, on: [ColorToken])] = [
        (.borderStrong, [.background]),
        (.pillOnSurface, [.background]),
        (.textTertiary, [.background, .selectionFill, .pill]),
        (.rail, [.background]),
        (.done, [.toDo, .borderStrong]),
    ]

    @Test("Words read at 4.5:1 on every ground, and marks at 3:1", arguments: looks)
    func ratiosHold(look: Look) {
        for (pairs, least) in [(Self.words, 4.5), (Self.marks, 3)] {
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
