import SwiftUI
import Testing
@testable import ColorTokens
@testable import DesignSystem

/// The Watch's colors are PlusPlus dark's, copied out of the asset catalog, which watchOS reads
/// in one appearance only. A colorset changed without its copy would leave the Watch a shade off.
/// Its grays are `GrayScale`'s own, no copy.
@Suite("Watch palette")
struct WatchPaletteTests {
    @Test(
        "Every color's copy for the Watch is PlusPlus dark's",
        arguments: ColorToken.allCases.filter { $0.gray(.standard) == nil },
        [ColorSchemeContrast.standard, .increased],
    )
    func watchColorIsDarks(token: ColorToken, contrast: ColorSchemeContrast) {
        var environment = EnvironmentValues()
        environment.colorScheme = .dark
        environment._colorSchemeContrast = contrast
        let dark = Color.pp(token).resolve(in: environment)
        let watch = WatchPalette[token, contrast]
        for (drawn, copied) in [
            (dark.red, watch.red), (dark.green, watch.green), (dark.blue, watch.blue),
            (dark.opacity, watch.opacity),
        ] {
            #expect(abs(drawn - copied) < 0.002, "\(token)")
        }
    }
}
