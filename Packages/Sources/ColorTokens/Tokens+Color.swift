import SwiftUI

/// Semantic color tokens.
///
/// Named for the job a color does, not the color it is, so a palette change touches only the
/// asset catalog and `Palette`. Light and dark pairs live in `Tokens.xcassets` under the raw
/// value; a case without a colorset renders clear, which the palette snapshot makes obvious.
/// Void's are `Palette`'s. A pair that falls short with Increase Contrast on, words under 4.5:1 or
/// a mark that means something under 3:1, has high-contrast colors beside it, in both.
public nonisolated enum ColorToken: String, CaseIterable, Sendable {
    /// Green: what's active, and a value that went up; also the ++ mark, and the controls that
    /// make something: the fill of the + that adds an exercise (`FloatingButtonStyle`), the one
    /// control filled green. One brand green in every
    /// look, the maintainer's choice: about 2:1 on Light's white, so Light takes a darker one,
    /// 4.5:1 or more, only while Increase Contrast is on. At least 4.5:1 on `background` in dark.
    case accent = "ppAccent"
    /// `accent` for something thin: a small +, words, the letters down the side of a list. In light
    /// it is a darker green, 2.9:1 on white, picked by eye on a phone, since the brand green there
    /// reads only as a filled shape or a bold mark; Increase Contrast takes `accent`'s dark green.
    /// In dark, the same green.
    case accentThin = "ppAccentThin"
    case background = "ppBackground"
    /// The navigation bar's own inline title, the system's label: black in light, white in
    /// dark, for a copy drawn by hand to match it (`BarSearchField`'s title).
    case barTitle = "ppBarTitle"
    /// Laid over the screen the drawer slides aside, deepening as the drawer opens.
    case dim = "ppDim"
    /// Purple: done. A finished exercise's node, and the bars of the sets done. Apart from
    /// `accent` in lightness as well as hue, so the two read apart without color.
    case done = "ppDone"
    /// Red: the heart rate now, its heart and the dot at its line's end, in the system's own reds.
    /// At least 3:1 on `background`.
    case heartRate = "ppHeartRate"
    /// The outline of a key-shaped button, and the title's resting cursor.
    case borderStrong = "ppBorderStrong"
    /// The + on its green circle: dark on the one green, in light too, and white on Increase
    /// Contrast's darker green.
    case onAccent = "ppOnAccent"
    /// Yellow: a set done at less than its plan asked, on the screen after a workout. Neither good
    /// nor bad, only different, so not a warning's red. At least 4.5:1 on `background` and on
    /// `well`, as it colors numbers.
    case less = "ppLess"
    /// The label on a primary key.
    case onPrimaryKey = "ppOnPrimaryKey"
    /// The fill of the one primary key on a screen, such as Start.
    case primaryKey = "ppPrimaryKey"
    /// The line that runs down a rail and its nodes at rest, one gray, and the loop beside it
    /// that marks a group of rows, a superset. At least 3:1 on `background` and on `well`, where a
    /// held superset's loop and line show.
    case rail = "ppRail"
    /// The fill of a neutral control on the screen: a filter's capsule, a chip, a gray pill, a
    /// secondary key's face. About 1.29:1 from `background` in both appearances: darker than the
    /// white screen in light, where `surfaceRaised`, white too, showed no edge.
    case pill = "ppPill"
    /// The fill of a neutral pill on a `surface` card, as Settings' "Manage in Apple Health": about
    /// 1.5:1 from the card in both appearances, where `pill`, the pill's fill on the
    /// screen, stands 1.14 to 1.17:1 from it and barely reads as a button.
    case pillOnSurface = "ppPillOnSurface"
    /// Something joining a rail, for the moment it joins: an added row's node draws in it, then
    /// settles to `rail`; a group's loop as a drop makes the group, then settling to
    /// `rail`. Never at rest, and never the line.
    case railJoin = "ppRailJoin"
    /// A set still to do: its bar, filled, at least 3:1 on `background` and on `well`. In light it
    /// is `rail`'s gray; in dark, one nearer the background, so `done` stands apart from it in
    /// lightness too.
    case toDo = "ppToDo"
    /// The ledge under a secondary key's `pill` face, darker than the face in both appearances:
    /// `well`'s dark, and in light `borderStrong`'s gray, where `well` is lighter than the face.
    case secondaryKeyLedge = "ppSecondaryKeyLedge"
    /// The fill under the place the drawer marks as showing: a step from the background in
    /// both appearances, further than `surface`.
    case selectionFill = "ppSelectionFill"
    /// The line between two parts of one fill, as in a Settings group: in an open value row,
    /// between its keys and the control under them. Further from `surface` than the system's.
    case separator = "ppSeparator"
    /// The soft shadow all around something lifted off the screen, such as a held row's card.
    case shadow = "ppShadow"
    case surface = "ppSurface"
    /// The fill of something lifted off the screen, such as a row held to be moved: lighter
    /// than `surface`, as if nearer the light, with no border. White in light, as the screen is,
    /// so there its shadow alone sets it off; a control's fill is `pill`.
    case surfaceRaised = "ppSurfaceRaised"
    case textPrimary = "ppTextPrimary"
    /// A step quieter than `textSecondary`: a finished exercise's detail line, under its name in
    /// `textSecondary`, so what is current reads brightest, and the words past Routine's ends.
    /// In light 4.7:1 on `background`, darker than `textTertiary`, where the line read too faint;
    /// in dark the same as it.
    case textQuiet = "ppTextQuiet"
    /// Placeholder text: the default title while it is being edited.
    case textSecondary = "ppTextSecondary"
    /// Small marks and labels: a set's caption, "next", a grip's dots.
    /// 3.4:1 on `background` in light.
    case textTertiary = "ppTextTertiary"
    /// A region sunk into the screen, flat, with no shadow: the rows of a superset while a drag
    /// changes it. Darker than `background` in both appearances, as if
    /// further from the light.
    case well = "ppWell"
}

extension Color {
    /// `Color.pp(.textPrimary)`. Call sites never reference a literal color. It resolves where
    /// it is drawn, from the environment (`isVoid`, the color scheme), so a choice changed
    /// at the root redraws every view under it with no change of identity.
    public nonisolated static func pp(_ token: ColorToken) -> Color {
        Color(TokenColor(token: token))
    }
}

/// A token's color in the look of wherever it is drawn: SwiftUI's own way to make a custom
/// color, a `ShapeStyle` resolving to `Color.Resolved`, so `Color.pp` stays a `Color` at every
/// call site (a view, a fill, `.opacity`, a `Canvas`, `resolve(in:)`).
nonisolated struct TokenColor: ShapeStyle, Hashable {
    let token: ColorToken

    func resolve(in environment: EnvironmentValues) -> Color.Resolved {
        #if os(watchOS)
        return WatchPalette[token, environment.colorSchemeContrast]
        #else
        guard environment.drawsVoid else {
            return Color(token.rawValue, bundle: .module).resolve(in: environment)
        }
        let palette: Palette = switch (environment.isOnSheet, environment.colorSchemeContrast) {
        case (false, .increased): .voidIncreased
        case (true, .increased): .voidSheetIncreased
        case (false, _): .void
        case (true, _): .voidSheet
        }
        return palette[token]
        #endif
    }
}

extension ShapeStyle where Self == Color {
    /// `.foregroundStyle(.pp(.textPrimary))`.
    public static func pp(_ token: ColorToken) -> Color {
        Color.pp(token)
    }
}
