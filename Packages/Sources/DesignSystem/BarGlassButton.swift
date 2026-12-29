#if os(iOS)
import SwiftUI

/// A button in the bar's own look, drawn outside the bar's own items: its label centered in its
/// own interactive glass, as tall as the search button and `width` wide, a circle when the two
/// match, or with none as wide as its words need, all of it taking the tap. The label keeps its own
/// colors: the bar's style tints nothing.
/// A press of any length works it, at every text size (`liftsUnderLargeLabel`).
public struct BarGlassButtonStyle: PrimitiveButtonStyle {
    let width: CGFloat?
    let growsWithText: Bool

    @ScaledMetric(relativeTo: .body) private var scaledHeight = Touch.minimum
    @State private var drawnWidth: CGFloat = 0

    public func makeBody(configuration: Configuration) -> some View {
        let height = growsWithText ? scaledHeight : Touch.minimum
        let size = CGSize(width: width.map { max($0, height) } ?? drawnWidth, height: height)
        Button(configuration)
            .buttonStyle(Glass(width: width == nil ? nil : size.width, height: height))
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { drawnWidth = $0 }
            .liftsUnderLargeLabel(size: size, action: configuration.trigger)
    }

    private struct Glass: ButtonStyle {
        let width: CGFloat?
        let height: CGFloat

        func makeBody(configuration: Configuration) -> some View {
            configuration.label.inBarGlass(width: width, height: height)
        }
    }
}

extension View {
    /// The bar's glass around a label, `height` tall and `width` wide, or with none as wide as the
    /// label and its padding: a button's in `barGlass`, and a menu's, which takes no such style.
    func inBarGlass(width: CGFloat? = nil, height: CGFloat = Touch.minimum) -> some View {
        padding(.horizontal, width == nil ? Spacing.md : 0)
            .frame(width: width, height: height)
            .contentShape(.capsule)
            .glassEffect(.regular.interactive(), in: .capsule)
    }
}

extension PrimitiveButtonStyle where Self == BarGlassButtonStyle {
    /// `.buttonStyle(.barGlass(width: 0))`: a circle as tall as the search button. Beside a button
    /// the bar draws, whose glass keeps its height at every text size, it doesn't grow either.
    public static func barGlass(width: CGFloat?, growsWithText: Bool = true) -> Self {
        BarGlassButtonStyle(width: width, growsWithText: growsWithText)
    }
}

/// `BarGlassButtonStyle` for a menu in the bar.
struct BarMenuStyle: ButtonStyle {
    var width: CGFloat?

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.inBarGlass(width: width)
    }
}

/// A menu behind a symbol, in the bar's round glass, for an item that holds it beside other
/// buttons, as the bar draws one that is alone in its item. `label` is what VoiceOver reads.
public struct BarGlyphMenu<Content: View>: View {
    private let label: String
    private let systemImage: String
    private let content: Content

    public init(_ label: String, systemImage: String, @ViewBuilder content: () -> Content) {
        self.label = label
        self.systemImage = systemImage
        self.content = content()
    }

    public var body: some View {
        Menu {
            content
        } label: {
            Image(systemName: systemImage)
                .font(.ppBarGlyph)
                .foregroundStyle(.pp(.textPrimary))
        }
        .menuStyle(.button)
        .buttonStyle(BarMenuStyle(width: Touch.minimum))
        .accessibilityLabel(label)
    }
}

/// The system's Close in its glass circle, as the bar draws it, in the label's own primary
/// white, not the search button's cream: Add exercise's Close and a chip sheet's ×. `label`
/// is what VoiceOver reads.
public struct GlassCloseButton: View {
    let label: String
    let action: () -> Void
    @Environment(\.displayScale) private var displayScale

    public init(_ label: String, action: @escaping () -> Void) {
        self.label = label
        self.action = action
    }

    public var body: some View {
        Button(role: .close, action: action) {
            Label(label, systemImage: "xmark")
                .labelStyle(.iconOnly)
                .font(.ppBarGlyph)
                // The bar sets the X a pixel left of the circle's middle and a pixel lower;
                // centered here, it sat that pixel off from the bar's own Close.
                .offset(x: -1 / displayScale, y: 1 / displayScale)
        }
        .buttonStyle(.barGlass(width: 0))
    }
}

#Preview {
    NavigationStack {
        Color.clear
            .navigationTitle("Add exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    GlassCloseButton("Close") { }
                }
                .sharedBackgroundVisibility(.hidden)
            }
    }
}
#endif
