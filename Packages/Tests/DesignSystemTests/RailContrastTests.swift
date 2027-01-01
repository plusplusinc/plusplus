import DesignSystem
import Foundation
import SwiftUI
import Testing

/// The rail's line, loops, and nodes are its only marks: a row's place in the workout, and a
/// superset's members, read from them alone, as the sets done and to do are from a row's bars.
/// WCAG 2's 3:1 for graphics holds them legible on the screen, on `surface`, a section's card,
/// and on `well`, where a held superset's rows show. In Light, the bars of sets to do were once
/// 1.8:1. A colorset can change with every snapshot re-recorded in good faith, so this computes
/// the ratios from the colors themselves.
@Suite("Rail contrast")
struct RailContrastTests {
    /// What `RailRow` and `RailStrokes` fill the line, loops, and nodes with, at rest and arriving,
    /// and the current node's and its pulse's green (`Rail+Stops`, `RailPulse`). A raised row's
    /// node is drawn on its card, not on these grounds. `toDo` is a row's bars for sets to do,
    /// whose done ones share the rail's `done`.
    private static let marks: [ColorToken] = [.rail, .railJoin, .done, .accent, .toDo]
    private static let grounds: [ColorToken] = [.background, .surface, .well]

    @Test(
        "The rail's and the set bars' colors keep 3:1 on the background, a card, and a well",
        arguments: [ColorScheme.dark, .light], [ColorSchemeContrast.standard, .increased],
    )
    func railColorsKeepContrast(scheme: ColorScheme, contrast: ColorSchemeContrast) {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        environment._colorSchemeContrast = contrast
        // The brand green is one color in every look, the maintainer's choice, about 2:1 on
        // Light's white; Increase Contrast's darker one is held to the ratio.
        let isBrandGreenOnWhite = scheme == .light && contrast == .standard
        for mark in Self.marks where !(mark == .accent && isBrandGreenOnWhite) {
            for ground in Self.grounds {
                let (drawn, under) = (
                    Color.pp(mark).resolve(in: environment),
                    Color.pp(ground).resolve(in: environment),
                )
                // The ratio is of opaque colors; a see-through one would read nearer its ground.
                #expect(drawn.opacity == 1 && under.opacity == 1, "\(mark) or \(ground) not opaque")
                let ratio = wcagContrast(drawn, under)
                // 2.77:1, until the maintainer picks a gray for the bars on a section's card.
                let isToDoOnDarkCard = mark == .toDo && ground == .surface && scheme == .dark
                withKnownIssue("Sets to do are too faint on a dark card") {
                    #expect(
                        ratio >= 3,
                        """
                        \(mark) on \(ground) is \(String(format: "%.2f", ratio)):1. Pick a color \
                        with at least 3:1 on both.
                        """,
                    )
                } when: {
                    isToDoOnDarkCard
                }
            }
        }
    }
}
