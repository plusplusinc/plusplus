import SwiftUI

nonisolated extension EnvironmentValues {
    /// Whether Void is on: `Color.pp` draws Void's colors rather than PlusPlus's
    /// wherever the color scheme is dark (`drawsVoid`), and PlusPlus's light ones where it
    /// is light.
    @Entry public var isVoid = false

    /// Void on, and drawn dark.
    package var drawsVoid: Bool {
        isVoid && colorScheme == .dark
    }
}

nonisolated extension EnvironmentValues {
    /// Whether what draws is on a sheet (`sheetGround()`), where Void draws a step up
    /// from the screen.
    @Entry package var isOnSheet = false
}
