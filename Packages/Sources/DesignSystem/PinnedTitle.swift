import SwiftUI

/// A screen's title kept small under its navigation bar once the large one has scrolled out of
/// sight there (`marksTitle(underBar:)`), for a bar whose buttons leave a name no room: over the
/// list, on the bar's own ground, the rows fading out into it. A long one wraps to a second line,
/// and shrinks only if two are not enough. Over the list rather than above it, so nothing moves as
/// it comes. As the bar's title does, a tap brings the large one back.
public struct PinnedTitle: View {
    private let title: String
    private let color: ColorToken
    private let isShown: Bool
    private let action: () -> Void

    public init(
        _ title: String,
        color: ColorToken = .textPrimary,
        isShown: Bool,
        action: @escaping () -> Void,
    ) {
        self.title = title
        self.color = color
        self.isShown = isShown
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Text(title)
                .font(.ppInlineTitle)
                .foregroundStyle(.pp(color))
                .lineLimit(2)
                .minimumScaleFactor(0.65)
                .multilineTextAlignment(.leading)
                // As the bar's own words, which stop growing at a size that leaves room for the
                // list.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Spacing.md)
                .padding(.vertical, Spacing.sm)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .background(Color.pp(.background))
        .overlay(alignment: .bottom) {
            LinearGradient(
                colors: [Color.pp(.background), Color.pp(.background).opacity(0)],
                startPoint: .top,
                endPoint: .bottom,
            )
            .frame(height: Spacing.md)
            .offset(y: Spacing.md)
            .allowsHitTesting(false)
        }
        .accessibilityShowsLargeContentViewer { Text(title) }
        .accessibilityAddTraits(.isHeader)
        .accessibilityHint("Scrolls to the top.")
        .animation(.fade) { $0.opacity(isShown ? 1 : 0) }
        .allowsHitTesting(isShown)
        .accessibilityShown(isShown)
    }
}

#Preview {
    ScrollView {
        VStack(alignment: .leading) {
            ForEach(0 ..< 30) { Text("Row \($0)").padding() }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    .overlay(alignment: .top) {
        PinnedTitle("Core and upper body with a warm-up for old backs", isShown: true) { }
    }
    .background { Color.pp(.background).ignoresSafeArea() }
}
