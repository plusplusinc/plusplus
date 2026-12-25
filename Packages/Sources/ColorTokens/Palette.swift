import SwiftUI

/// Void's value for every `ColorToken` (dark with `isVoid` on), on the screen and on a
/// sheet, worked out from a ground and PlusPlus dark's text, active, done, and arriving colors.
/// PlusPlus's own are the asset catalog's colorsets.
package nonisolated struct Palette: Sendable {
    private let colors: [ColorToken: Color.Resolved]

    package subscript(_ token: ColorToken) -> Color.Resolved {
        colors[token] ?? Color.Resolved(red: 0, green: 0, blue: 0, opacity: 0)
    }

    /// True black, for an OLED screen, drawn as iOS draws its own dark: neutral grays, nothing
    /// warm, and pure white text.
    static let void = Self(ground: 0x000000)

    /// A sheet over Void stands on iOS's own sheet gray, a clear step up from the black
    /// screen, with every neutral on it stepped from that: in the screen's black a sheet had no
    /// edge, and a card on it none either.
    package static let voidSheet = Self(ground: 0x1C1C1E)

    /// The two with Increase Contrast on.
    static let voidIncreased = Self(ground: 0x000000, isIncreased: true)
    static let voidSheetIncreased = Self(ground: 0x1C1C1E, isIncreased: true)

    /// The ground of Void's screen under an open drawer, so the screen reads lifted above the
    /// black drawer, where a dimmed black screen showed no edge against it: about half the
    /// sheets' step off black (1.11:1 to the sheets' 1.23:1), quieter than a sheet. A step lower,
    /// 0F0F10 (1.10:1), still showed an edge on the simulator, but an OLED screen crushes the
    /// last steps above black.
    static let voidUnderDrawer = RGB(0x111113)

    /// The drawer's dim (`dim`): a gray twice `voidUnderDrawer`, at half, so over the black
    /// screen it lands on that ground, and every step above black dims in place rather than
    /// flattening. PlusPlus's dim is black at half.
    private static let dim = RGB(
        red: 2 * voidUnderDrawer.red,
        green: 2 * voidUnderDrawer.green,
        blue: 2 * voidUnderDrawer.blue,
    ).resolved(opacity: 0.5)

    /// Every neutral is mixed in OKLab from the ground toward the white text, so it carries the
    /// ground's tint, as far from the ground as PlusPlus dark's own gray for that job stands from
    /// its ground in WCAG 2 contrast: the card 1.13, the chip 1.29, a pill on a card 1.69, the
    /// lines 1.89 to 2.24, a set
    /// to do 3.14, the rail 3.95, the quieter text 5.93. Contrast, not a share of the way to the
    /// text, as near black a share is too small to see: a share made the card `010101`. The well
    /// sinks below the ground, as PlusPlus dark's does, where the ground has room below it, and
    /// rises a step on black. The meaningful colors are PlusPlus dark's, moved in lightness only
    /// where a job's contrast needs it, which on these grounds it doesn't.
    ///
    /// With Increase Contrast on, the steps are those of PlusPlus dark's high-contrast colors, and
    /// purple lightens until it stands 3:1 from a set to do, the track its bars fill.
    private init(ground: UInt32, isIncreased: Bool = false) {
        let background = RGB(ground)
        let white = RGB(0xFFFFFF)
        func stepped(_ ratio: Double, below: Bool = false) -> RGB {
            Self.gray(from: background, toward: white, ratio, below: below)
        }
        func nudged(_ color: RGB, _ ratio: Double, on grounds: [RGB]) -> RGB {
            nudge(color, to: ratio, on: grounds, awayFrom: background)
        }
        let surface = stepped(1.13)
        let raised = stepped(1.29)
        let sunk = stepped(1.09, below: true)
        let well = contrast(sunk, background) < 1.08 ? stepped(1.11) : sunk
        let marks = [background, well]
        let rail = nudged(stepped(3.95), 3, on: marks)
        let textSecondary = nudged(
            stepped(isIncreased ? 9.44 : 5.93), 4.5, on: [background, surface, raised],
        )
        let toDo = stepped(3.14)
        let done = nudged(RGB(0xB08CF0), 3, on: marks)
        let accent = nudged(RGB(0x46D17C), 4.5, on: marks)
        let black = RGB(0x000000)
        colors = [
            .background: background.resolved(),
            .textPrimary: white.resolved(),
            .barTitle: white.resolved(),
            .primaryKey: white.resolved(),
            .onPrimaryKey: background.resolved(),
            .onAccent: background.resolved(),
            .surface: surface.resolved(),
            .surfaceRaised: raised.resolved(),
            .selectionFill: raised.resolved(),
            .pill: raised.resolved(),
            .secondaryKeyLedge: well.resolved(),
            .pillOnSurface: stepped(isIncreased ? 3.05 : 1.69).resolved(),
            .borderStrong: stepped(isIncreased ? 3.95 : 1.89).resolved(),
            .separator: stepped(2.24).resolved(),
            .toDo: toDo.resolved(),
            .well: well.resolved(),
            .textSecondary: textSecondary.resolved(),
            .rail: rail.resolved(),
            .textQuiet: (isIncreased ? stepped(6.53) : rail).resolved(),
            .textTertiary: (isIncreased ? stepped(6.53) : rail).resolved(),
            .accent: accent.resolved(),
            .accentThin: accent.resolved(),
            .done: (isIncreased ? nudged(done, 3, on: [toDo]) : done).resolved(),
            .heartRate: nudged(RGB(isIncreased ? 0xFF6165 : 0xFF4245), 3, on: marks).resolved(),
            .less: nudged(RGB(0xE9C46A), 4.5, on: marks).resolved(),
            .railJoin: nudged(RGB(0x5CA8F5), 3, on: marks).resolved(),
            .dim: Self.dim,
            .shadow: black.resolved(opacity: 0.4),
        ]
    }

    /// The OKLab mix from `ground` toward `text` that stands `ratio` from `ground` in WCAG 2
    /// contrast, found by halving; `below` goes past `ground` away from `text` instead, and
    /// stops at black where there is no room for the ratio.
    private static func gray(
        from ground: RGB,
        toward text: RGB,
        _ ratio: Double,
        below: Bool,
    ) -> RGB {
        var (short, past) = (0.0, 1.0)
        for _ in 0 ..< 30 {
            let fraction = (short + past) / 2
            if contrast(mix(ground, text, below ? -fraction : fraction), ground) < ratio {
                short = fraction
            } else {
                past = fraction
            }
        }
        return mix(ground, text, below ? -past : past)
    }
}
