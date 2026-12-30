#if os(iOS)
import SwiftUI

/// A screen's title kept small in the bar once the large one has gone under it
/// (`marksTitle(underBar:)`), from the leading button to the trailing ones (`inBarTitle`). One too
/// long for a line wraps to a second, shrinks if two are not enough, and is cut after that. A tap
/// brings the large one back.
///
/// It comes up into the row from the bar's lower edge as the large one goes under that edge, and
/// down out of it as that comes back, so the title moves rather than one fading for the other.
/// Reduce Motion fades it.
public struct BarTitle: View {
    private let title: String
    private let color: ColorToken
    private let isShown: Bool
    private let delay: TimeInterval
    private let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// It comes up `delay` after `isShown`, for what is in its place to go first.
    public init(
        _ title: String,
        color: ColorToken = .textPrimary,
        isShown: Bool,
        delay: TimeInterval = 0,
        action: @escaping () -> Void,
    ) {
        self.title = title
        self.color = color
        self.isShown = isShown
        self.delay = delay
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Text(title)
                .font(.ppInlineTitle)
                // Past it two lines no longer fit the bar's height, which doesn't grow.
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .foregroundStyle(.pp(color))
                .lineLimit(2)
                .minimumScaleFactor(Self.smallest)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .animation((reduceMotion ? Animation.fade : .snappy).delay(isShown ? delay : 0)) { title in
            title
                .offset(y: isShown || reduceMotion ? 0 : Touch.minimum)
                .opacity(isShown || !reduceMotion ? 1 : 0)
        }
        .frame(height: Touch.minimum)
        .clipped()
        .allowsHitTesting(isShown)
        // A heading, as the system's own bar title is.
        .accessibilityAddTraits(.isHeader)
        .accessibilityHint("Scrolls to the top.")
        .accessibilityShown(isShown)
    }

    /// As small as it reads at a glance.
    private static let smallest = 0.7
}

#Preview {
    VStack(spacing: Spacing.md) {
        ForEach(["Leg day", "Core and upper body with a warm-up for old backs"], id: \.self) {
            BarTitle($0, isShown: true) { }
                .frame(width: 160)
        }
    }
    .padding()
    .background(Color.pp(.background))
}
#endif
