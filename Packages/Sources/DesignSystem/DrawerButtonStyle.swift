import SwiftUI

/// A place the drawer goes: its icon and name, with no outline, taking taps across the drawer's
/// width. The place showing sits on a rounded fill, icon and name, the icon column's center as
/// far from the fill's left edge as from its top, one left edge for every place. A press shows
/// nothing of its own: the mark sliding to
/// the place tapped is the answer, and a dim or a fill under the finger read as a second,
/// weaker sign beside it.
public struct DrawerButtonStyle: ButtonStyle {
    private let isSelected: Bool

    public init(isSelected: Bool) {
        self.isSelected = isSelected
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(DrawerLabelStyle(isSelected: isSelected))
            .font(.ppDrawerItem)
            .foregroundStyle(.pp(.textPrimary))
            .multilineTextAlignment(.leading)
            .contentShape(.rect)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct DrawerLabelStyle: LabelStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        DrawerLabel(icon: configuration.icon, title: configuration.title, isSelected: isSelected)
    }
}

/// The icon centered in a column of one width for every place, then the name, a little apart.
private struct DrawerLabel<Icon: View, Title: View>: View {
    let icon: Icon
    let title: Title
    let isSelected: Bool

    /// Wide enough for a place's symbol, and scaled with its text.
    @ScaledMetric(relativeTo: .body) private var iconColumn: CGFloat = 26
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        HStack(spacing: 0) {
            icon
                .frame(width: iconColumn)
            // A place is one word, which at the largest sizes would break mid-word beside its
            // icon; it shrinks a little to stay whole instead.
            title
                .lineLimit(1)
                .minimumScaleFactor(placeNameScale)
                .padding(.leading, drawerInset)
        }
        .padding(.leading, iconLead)
        .padding(.trailing, fillTrailingInset + drawerInset)
        .padding(.vertical, Spacing.xs)
        .frame(maxWidth: .infinity, minHeight: Touch.minimum, alignment: .leading)
        .background {
            if isSelected {
                GeometryReader { proxy in
                    fill(in: proxy.size)
                }
            }
        }
    }

    /// The fill of the place showing: its left edge as far from the icon column's center as
    /// the row's top is, so the icon sits evenly inside its corner, and inset from the drawer's
    /// trailing edge. Measured from the column, not the symbol, so every place's fill starts at
    /// one left edge whatever its symbol's width. Within `drawerMarks()` it is one mark that
    /// slides from row to row as the place changes inside an animation; the row it leaves
    /// drops its own at once, so no second fill fades. With Increase Contrast on it is outlined,
    /// as its fill is a step under 3:1 from the drawer.
    private func fill(in size: CGSize) -> some View {
        let leading = max(0, iconLead + iconColumn / 2 - size.height / 2)
        let shape = RoundedRectangle(cornerRadius: Radius.key, style: .continuous)
        return shape
            .fill(.pp(.selectionFill))
            .overlay {
                if contrast == .increased {
                    shape.strokeBorder(.pp(.textTertiary), lineWidth: 1.5)
                }
            }
            .frame(width: max(0, size.width - fillTrailingInset - leading), height: size.height)
            .padding(.leading, leading)
            .modifier(DrawerMarkMatch())
            .transition(.identity)
    }
}

/// One mark across a drawer's places, where `drawerMarks()` gives them a namespace.
private struct DrawerMarkMatch: ViewModifier {
    @Environment(\.drawerMarkSpace) private var space

    func body(content: Content) -> some View {
        if let space {
            content.matchedGeometryEffect(id: "mark", in: space)
        } else {
            content
        }
    }
}

extension View {
    /// Makes the mark of the place showing, across the drawer places inside, one mark that
    /// slides from the old place to the new as the place changes inside an animation.
    public func drawerMarks() -> some View {
        modifier(DrawerMarkSpace())
    }
}

private struct DrawerMarkSpace: ViewModifier {
    @Namespace private var space

    func body(content: Content) -> some View {
        content.environment(\.drawerMarkSpace, space)
    }
}

extension EnvironmentValues {
    @Entry var drawerMarkSpace: Namespace.ID?
}

/// How far a place's name may shrink to fit on its line.
private let placeNameScale: CGFloat = 0.7

/// How far a place's name sits from its icon's column.
private let drawerInset = Spacing.sm + Spacing.xs

/// How far a place's icon column sits in from the row's leading edge: far enough that the fill
/// of the place showing, half the row's height to the left of the column's center, stays clear
/// of the drawer's edge.
private let iconLead: CGFloat = 17

/// How far the fill of the place showing stops short of the row's trailing edge.
private let fillTrailingInset = Spacing.sm

extension ButtonStyle where Self == DrawerButtonStyle {
    /// `.buttonStyle(.drawer(isSelected: true))`: marked as the place showing.
    public static func drawer(isSelected: Bool) -> DrawerButtonStyle {
        DrawerButtonStyle(isSelected: isSelected)
    }
}

#Preview {
    VStack(spacing: Spacing.xs) {
        Button("Workouts", systemImage: "checklist") { }
            .buttonStyle(.drawer(isSelected: true))
        Button("Workouts", systemImage: "checklist") { }
            .buttonStyle(.drawer(isSelected: false))
    }
    .padding()
    .background(Color.pp(.background))
}

extension View {
    /// A key's press, dimmed: dimming, not scaling, so nothing around it moves.
    func keyPress(isPressed: Bool) -> some View {
        opacity(isPressed ? 0.6 : 1).keyPressAnimation(isPressed: isPressed)
    }

    /// A key's press: down at once, as a finger lands, and back up quickly on release. Left to
    /// the system, the release eased back over half a second.
    func keyPressAnimation(isPressed: Bool) -> some View {
        animation(isPressed ? nil : .quickChange, value: isPressed)
    }
}
