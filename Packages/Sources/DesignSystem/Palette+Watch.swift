import SwiftUI

/// PlusPlus dark on the Watch. watchOS has no light and dark: its asset catalogs keep a
/// colorset's one appearance for any, so `Color(_:bundle:)` there draws the light values. The
/// Watch draws PlusPlus dark's instead, copied from `Tokens.xcassets`, which
/// `WatchPaletteTests` holds them to, those with Increase Contrast on too.
nonisolated enum WatchPalette {
    static let hex: [ColorToken: (rgb: UInt32, opacity: Double)] = [
        .accent: (0x46D17C, 1),
        .accentThin: (0x46D17C, 1),
        .background: (0x201F1D, 1),
        .barTitle: (0xFFFFFF, 1),
        .borderStrong: (0x4E4B43, 1),
        .dim: (0x000000, 0.5),
        .done: (0xB08CF0, 1),
        .heartRate: (0xFF4245, 1),
        .less: (0xE9C46A, 1),
        .onAccent: (0x161616, 1),
        .onPrimaryKey: (0x161616, 1),
        .pill: (0x34322D, 1),
        .pillOnSurface: (0x45443F, 1),
        .primaryKey: (0xF0EDE6, 1),
        .rail: (0x7E7C76, 1),
        .railJoin: (0x5CA8F5, 1),
        .secondaryKeyLedge: (0x181715, 1),
        .selectionFill: (0x34322D, 1),
        .separator: (0x585650, 1),
        .shadow: (0x000000, 0.4),
        .surface: (0x2A2925, 1),
        .surfaceRaised: (0x34322D, 1),
        .textPrimary: (0xF0EDE6, 1),
        .textQuiet: (0x7C7B75, 1),
        .textSecondary: (0x9D9B96, 1),
        .textTertiary: (0x7C7B75, 1),
        .toDo: (0x6E6C66, 1),
        .well: (0x181715, 1),
    ]

    /// The colors that change with Increase Contrast on.
    static let increasedHex: [ColorToken: UInt32] = [
        .borderStrong: 0x7E7C76,
        .done: 0xD2BDFA,
        .heartRate: 0xFF6165,
        .pillOnSurface: 0x6C6A64,
        .railJoin: 0x8CC4FA,
        .textQuiet: 0xA5A39D,
        .textSecondary: 0xC6C4BE,
        .textTertiary: 0xA5A39D,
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
