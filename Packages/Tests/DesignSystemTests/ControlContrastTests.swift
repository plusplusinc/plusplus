import DesignSystem
import SwiftUI
import Testing

/// A neutral control is its fill: a filter's capsule, a chip, a gray pill, and a secondary key
/// have no border. In light their fill was once the screen's own white, and they vanished, with
/// every dark snapshot still matching. So this computes the steps from the colors themselves.
@Suite("Control contrast")
struct ControlContrastTests {
    @Test(
        "A neutral control's fill stands off the screen, and a secondary key's ledge is darker",
        arguments: [ColorScheme.dark, .light],
    )
    func controlFillsShow(scheme: ColorScheme) {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        let (pill, ledge, screen) = (
            Color.pp(.pill).resolve(in: environment),
            Color.pp(.secondaryKeyLedge).resolve(in: environment),
            Color.pp(.background).resolve(in: environment),
        )
        let step = wcagContrast(pill, screen)
        #expect(step >= 1.25, "pill is \(String(format: "%.2f", step)):1 from the screen")
        let lip = wcagContrast(ledge, pill)
        #expect(lip >= 1.3, "the ledge is \(String(format: "%.2f", lip)):1 from the key's face")
        #expect(
            ledge.linearRed + ledge.linearGreen + ledge.linearBlue
                < pill.linearRed + pill.linearGreen + pill.linearBlue,
            "the ledge is lighter than the key's face",
        )
    }

    /// The brand green is one color in light and dark, the maintainer's choice, under 3:1 on
    /// light's grounds; Increase Contrast takes a darker one there. The + on the green circle
    /// reads on either.
    @Test(
        "The green is one color, and reads on a pill in dark or with Increase Contrast on",
        arguments: [ColorScheme.dark, .light], [ColorSchemeContrast.standard, .increased],
    )
    func green(scheme: ColorScheme, contrast: ColorSchemeContrast) {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        environment._colorSchemeContrast = contrast
        func color(_ token: ColorToken) -> Color.Resolved {
            Color.pp(token).resolve(in: environment)
        }
        var dark = EnvironmentValues()
        dark.colorScheme = .dark
        if scheme == .light, contrast == .standard {
            #expect(color(.accent) == Color.pp(.accent).resolve(in: dark))
        } else {
            // On an offer's small capsule it is a mark, held to the 3:1 for graphics.
            #expect(wcagContrast(color(.accent), color(.pill)) >= 3)
        }
        #expect(wcagContrast(color(.onAccent), color(.accent)) >= 4.5)
    }
}
