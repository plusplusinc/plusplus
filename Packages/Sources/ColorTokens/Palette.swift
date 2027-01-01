import SwiftUI

/// What Void (dark with `isVoid` on) draws apart from its grays, which are `GrayScale.void` and
/// `voidSheet`: pure white text and keys, and a dim of its own. Every other color is PlusPlus
/// dark's.
package nonisolated enum Palette {
    /// The ground of Void's screen under an open drawer, so the screen reads lifted above the
    /// black drawer, where a dimmed black screen showed no edge against it: about half the
    /// sheets' step off black (1.11:1 to the sheets' 1.23:1), quieter than a sheet. A step lower,
    /// 0F0F10 (1.10:1), still showed an edge on the simulator, but an OLED screen crushes the
    /// last steps above black.
    static let voidUnderDrawer = RGB(0x111113)

    /// A sheet's ground in Void, for the system, which draws it outside the sheet's environment.
    package static let voidSheetGround = RGB(GrayScale.voidSheet.ground).resolved()

    /// Void's own color for `token`; nil where it draws PlusPlus dark's.
    static func void(_ token: ColorToken) -> Color.Resolved? {
        switch token {
        case .textPrimary, .primaryKey: RGB(0xFFFFFF).resolved()
        case .dim: dim
        default: nil
        }
    }

    /// The drawer's dim (`dim`): a gray twice `voidUnderDrawer`, at half, so over the black
    /// screen it lands on that ground, and every step above black dims in place rather than
    /// flattening. PlusPlus's dim is black at half.
    private static let dim = RGB(
        red: 2 * voidUnderDrawer.red,
        green: 2 * voidUnderDrawer.green,
        blue: 2 * voidUnderDrawer.blue,
    ).resolved(opacity: 0.5)
}
