import SwiftUI

/// A step of the app's gray scale, from the screen up to the quieter words. A `ColorToken` names
/// its step (`ColorToken.gray`), never a gray of its own.
nonisolated enum Gray: CaseIterable, Sendable {
    /// The screen, or a sheet.
    case ground
    /// A card on the ground, and the region a held superset sits in.
    case card
    /// A control on the ground, and a row lifted off it.
    case control
    /// The picked part of a control in dark, and a pill on a card.
    case picked
    /// A separator, an outline, and the light key's ledge.
    case line
    /// A set to do, the rail, and the quietest words.
    case mark
    /// The words beside the main ones.
    case words
}

/// Every gray the app draws: seven steps a look. To change one, or add one, edit it here;
/// `GrayScaleTests` fails on a gray from anywhere else.
///
/// Each dark look's steps stand as far from its ground as the others', in WCAG 2 contrast: 1.13,
/// 1.29, 1.69, 2.24, 3.95, and 5.93. So `mark` is 3:1 or more on `ground`, `card`, and `control`.
/// PlusPlus dark's are warm, and Void's neutral, as iOS draws its own dark.
///
/// With Increase Contrast on, `picked` and `line` stand 3:1 from the ground, and the words 4.5:1
/// from a card. `line` is 3:1 from a card too and no further, so the done purple stands 3:1 from
/// it.
nonisolated struct GrayScale: Sendable {
    let steps: [Gray: UInt32]
    /// What a token draws in light in place of its step's gray: on white a few jobs stand apart
    /// that share a step in the dark looks, which have none.
    var own: [ColorToken: UInt32] = [:]

    static let dark = Self(steps: [
        .ground: 0x201F1D, .card: 0x2A2925, .control: 0x34322D, .picked: 0x45443F,
        .line: 0x585650, .mark: 0x7E7C76, .words: 0x9D9B96,
    ])
    static let darkIncreased = Self(steps: [
        .ground: 0x201F1D, .card: 0x2A2925, .control: 0x34322D, .picked: 0x6C6A64,
        .line: 0x74726E, .mark: 0xA5A39D, .words: 0xC6C4BE,
    ])

    /// True black, for an OLED screen.
    static let void = Self(steps: [
        .ground: 0x000000, .card: 0x131313, .control: 0x202020, .picked: 0x343434,
        .line: 0x474747, .mark: 0x6C6C6C, .words: 0x888888,
    ])
    static let voidIncreased = Self(steps: [
        .ground: 0x000000, .card: 0x131313, .control: 0x202020, .picked: 0x5B5B5B,
        .line: 0x636363, .mark: 0x909090, .words: 0xAEAEAE,
    ])

    /// A sheet over Void stands on iOS's own sheet gray, a clear step up from the black screen: in
    /// the screen's black it had no edge, and a card on it none either.
    static let voidSheet = Self(steps: [
        .ground: 0x1C1C1E, .card: 0x262728, .control: 0x2F3031, .picked: 0x414243,
        .line: 0x535355, .mark: 0x79797B, .words: 0x98989A,
    ])
    static let voidSheetIncreased = Self(steps: [
        .ground: 0x1C1C1E, .card: 0x262728, .control: 0x2F3031, .picked: 0x676869,
        .line: 0x707072, .mark: 0xA0A1A2, .words: 0xC1C1C1,
    ])

    static let light = Self(
        steps: [
            .ground: 0xFFFFFF, .card: 0xF4F3F1, .control: 0xE4E2DE, .picked: 0xCBC9C3,
            .line: 0xD2D0CA, .mark: 0x8A8885, .words: 0x666460,
        ],
        own: [
            .surfaceRaised: 0xFFFFFF, .selectionFill: 0xEBE9E5, .borderStrong: 0xC2C0BA,
            .textQuiet: 0x75736F, .onAccent: 0x161616,
        ],
    )
    static let lightIncreased = Self(
        steps: [
            .ground: 0xFFFFFF, .card: 0xF4F3F1, .control: 0xE4E2DE, .picked: 0x908E89,
            .line: 0x8A8885, .mark: 0x605E5A, .words: 0x4C4A46,
        ],
        own: [.surfaceRaised: 0xFFFFFF, .selectionFill: 0xEBE9E5],
    )

    /// The scale `environment` draws. watchOS has no light and dark, so the Watch draws PlusPlus
    /// dark's.
    static func drawn(in environment: EnvironmentValues) -> Self {
        let isIncreased = environment.colorSchemeContrast == .increased
        #if os(watchOS)
        return isIncreased ? darkIncreased : dark
        #else
        return switch (environment.colorScheme, environment.isVoid, environment.isOnSheet) {
        case (.dark, true, true): isIncreased ? voidSheetIncreased : voidSheet
        case (.dark, true, false): isIncreased ? voidIncreased : void
        case (.dark, false, _): isIncreased ? darkIncreased : dark
        default: isIncreased ? lightIncreased : light
        }
        #endif
    }

    subscript(_ gray: Gray) -> Color.Resolved {
        RGB(steps[gray] ?? 0).resolved()
    }

    /// What `token` draws: light's own gray for it, or its step's; nil for a token with no step.
    func color(_ token: ColorToken, _ contrast: ColorSchemeContrast) -> Color.Resolved? {
        token.gray(contrast).map { gray in
            own[token].map { RGB($0).resolved() } ?? self[gray]
        }
    }
}

nonisolated extension ColorToken {
    /// The step of the scale a token draws. Nil for a color, for the text and light keys past the
    /// scale's far end, and for the blacks: `dim`, `shadow`, and `secondaryKeyLedge`.
    func gray(_ contrast: ColorSchemeContrast) -> Gray? {
        switch self {
        case .background, .onAccent, .onPrimaryKey: .ground
        case .surface: .card
        case .pill, .selectionFill, .surfaceRaised: .control
        case .pillOnSurface: .picked
        case .borderStrong, .separator: .line
        // With Increase Contrast on the words step up, and these stay low enough for the done
        // purple to stand 3:1 from them.
        case .rail, .toDo: contrast == .increased ? .line : .mark
        case .textQuiet, .textTertiary: .mark
        case .textSecondary: .words
        case .accent, .accentThin, .barTitle, .dim, .done, .heartRate, .primaryKey, .railJoin,
             .secondaryKeyLedge, .shadow, .textPrimary: nil
        }
    }
}
