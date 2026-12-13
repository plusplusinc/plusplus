import SwiftUI

/// The spacing ramp. Anything not on this scale is a bug, not a refinement.
public nonisolated enum Spacing {
    /// A hairline gap, such as between a row's name and its detail line.
    public static let xxs: CGFloat = 2
    public static let xs: CGFloat = 4
    public static let sm: CGFloat = 8
    public static let md: CGFloat = 16
    public static let lg: CGFloat = 24
    public static let xl: CGFloat = 32
}

/// The least a control takes touches over at the default text size: Apple's 44 pt.
public nonisolated enum Touch {
    public static let minimum: CGFloat = 44
}

public enum Radius {
    /// A tight label's rectangle (`Tags`): square enough not to read as a capsule.
    public static let tag: CGFloat = 5
    public static let sm: CGFloat = 8
    /// A key-shaped button.
    public static let key: CGFloat = 11
    /// A card of rows: a Settings group, a Routine card. Concentric with a key inset
    /// `Spacing.sm` inside it.
    public static let card: CGFloat = Spacing.sm + key
}
