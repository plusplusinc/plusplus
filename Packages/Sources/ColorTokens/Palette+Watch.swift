import SwiftUI

/// PlusPlus dark on the Watch, but for its grays, which are `GrayScale.dark`. watchOS has no light
/// and dark: its asset catalogs keep a colorset's one appearance for any, so `Color(_:bundle:)`
/// there draws the light values. The Watch draws PlusPlus dark's instead, copied from
/// `Tokens.xcassets`, which `WatchPaletteTests` holds them to, those with Increase Contrast on too.
nonisolated enum WatchPalette {
    static let hex: [ColorToken: (rgb: UInt32, opacity: Double)] = [
        .accent: (0x46D17C, 1),
        .accentThin: (0x46D17C, 1),
        .barTitle: (0xFFFFFF, 1),
        .dim: (0x000000, 0.5),
        .done: (0xB08CF0, 1),
        .heartRate: (0xFF4245, 1),
        .primaryKey: (0xF0EDE6, 1),
        .railJoin: (0x5CA8F5, 1),
        .secondaryKeyLedge: (0x000000, 1),
        .shadow: (0x000000, 0.4),
        .textPrimary: (0xF0EDE6, 1),
    ]

    /// The colors that change with Increase Contrast on.
    static let increasedHex: [ColorToken: UInt32] = [
        .done: 0xD9C7FB,
        .heartRate: 0xFF6165,
        .railJoin: 0x8CC4FA,
    ]

    static subscript(_ token: ColorToken, contrast: ColorSchemeContrast) -> Color.Resolved {
        if contrast == .increased, let color = increasedHex[token] {
            return RGB(color).resolved()
        }
        guard let color = hex[token] else {
            return Color.Resolved(red: 0, green: 0, blue: 0, opacity: 0)
        }
        return RGB(color.rgb).resolved(opacity: color.opacity)
    }
}
