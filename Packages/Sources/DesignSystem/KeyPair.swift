import SwiftUI

/// Two keys at the bottom, in the one key's place: a wide one, and a narrow gray one 8 pt from it
/// at `narrowEdge`. To the bar they are one more key, so they swap with the others as any two keys
/// do. They stand on a plate of the screen's color in the one key's shape, so no row shows between
/// them. The screens' pairs are `CountKeys` and `PausedKeys`.
struct KeyPair<Narrow: View, Wide: View>: View {
    let narrowEdge: HorizontalEdge
    @ViewBuilder let narrow: Narrow
    @ViewBuilder let wide: Wide

    /// The narrow key's width at the default text size, as drawn.
    @ScaledMetric(relativeTo: .title3) private var narrowWidth: CGFloat = 112
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: Spacing.sm) {
            if narrowEdge == .leading {
                narrowKey
            }
            wide
            if narrowEdge == .trailing {
                narrowKey
            }
        }
        // On a plate of the screen's own color, the one key's footprint, so the rows running on
        // under the bar show no more between the two keys than around the one: through the gap,
        // a row's words were readable.
        .background(Capsule().fill(.pp(.background)))
    }

    private var narrowKey: some View {
        narrow
            .buttonStyle(.secondaryKey)
            // At the accessibility sizes its scaled width left the wide key a letter wide, its
            // words stacked: there it takes only its own words' room.
            .frame(width: dynamicTypeSize.isAccessibilitySize ? nil : narrowWidth)
            .fixedSize(horizontal: dynamicTypeSize.isAccessibilitySize, vertical: false)
    }
}
