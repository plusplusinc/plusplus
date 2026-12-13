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
        // The green + on an offer's small capsule is a mark, held to the 3:1 for graphics.
        let plus = wcagContrast(Color.pp(.accent).resolve(in: environment), pill)
        #expect(plus >= 3, "accent is \(String(format: "%.2f", plus)):1 on pill")
        let lip = wcagContrast(ledge, pill)
        #expect(lip >= 1.3, "the ledge is \(String(format: "%.2f", lip)):1 from the key's face")
        #expect(
            ledge.linearRed + ledge.linearGreen + ledge.linearBlue
                < pill.linearRed + pill.linearGreen + pill.linearBlue,
            "the ledge is lighter than the key's face",
        )
    }
}
