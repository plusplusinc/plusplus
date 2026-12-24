import SwiftUI

/// A row that counts what was done: a title at the leading edge, its count at the trailing edge
/// in purple with SF Mono numbers, and under them a bar the row's width whose purple fill is
/// `fraction` of it, on a `toDo` track. A stressed row's title reads in primary text at the row
/// title's weight, the others' in secondary text. After the count a small chevron says a tap
/// opens the row in place, turning up while `isOpen`, at once with Reduce Motion; the caller makes
/// the row a button and draws what it opens. VoiceOver reads the row as one element, `spoken`. At
/// the accessibility sizes the count moves under the title. It has no room of its own above or
/// below: a list of them spaces them, with no line between, as the bars part them.
public struct CountRow: View {
    private let title: String
    private let count: String
    private let fraction: Double
    private let isStressed: Bool
    private let isOpen: Bool
    private let spoken: String

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        _ title: String,
        count: String,
        fraction: Double,
        isStressed: Bool,
        isOpen: Bool = false,
        spoken: String,
    ) {
        self.title = title
        self.count = count
        self.fraction = fraction
        self.isStressed = isStressed
        self.isOpen = isOpen
        self.spoken = spoken
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                titleAndCount
                Image(systemName: "chevron.down")
                    .font(.ppCaption.weight(.semibold))
                    .foregroundStyle(.pp(.textSecondary))
                    // Its own animation, for the turn alone: the button's release animation turned
                    // it with Reduce Motion on, and it has to move with its row.
                    .animation(reduceMotion ? nil : .tapChange) {
                        $0.rotationEffect(.degrees(isOpen ? -180 : 0))
                    }
                    .accessibilityHidden(true)
            }
            FillBar(fraction: fraction)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var titleAndCount: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xxs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.sm))
        return layout {
            Text(title)
                .font(isStressed ? .ppRowTitle : .ppWorkoutName)
                .foregroundStyle(.pp(isStressed ? .textPrimary : .textSecondary))
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(AttributedString.monoNumbers(count, font: .ppRowDetailNumber))
                .font(.ppRowDetail)
                .foregroundStyle(.pp(.done))
                .fixedSize()
        }
    }
}

/// A thin bar across its width: `fraction` of it, from the leading edge, filled `done` purple,
/// on a faint gray track; an empty track at 0. Sized with the detail line's text. With
/// Differentiate Without Color on, the track is an outline.
public struct FillBar: View {
    private let fraction: Double

    @Environment(\.colorScheme) private var scheme
    @ScaledMetric(relativeTo: .subheadline) private var height: CGFloat = 4

    public init(fraction: Double) {
        self.fraction = fraction
    }

    public var body: some View {
        SolidOrOutline(shape: Capsule(), color: .faintBar(in: scheme), isSolid: false)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule()
                        .fill(.pp(.done))
                        .frame(width: proxy.size.width * fraction.clamped(to: 0 ... 1))
                        .opacity(fraction > 0 ? 1 : 0)
                }
            }
            .frame(height: height)
            .accessibilityHidden(true)
    }
}

#Preview {
    VStack(spacing: Spacing.lg) {
        CountRow("Core", count: "0", fraction: 0, isStressed: true, spoken: "Core")
        CountRow("Arms", count: "4", fraction: 0.25, isStressed: true, isOpen: true, spoken: "Arms")
        CountRow("Legs", count: "16", fraction: 1, isStressed: false, spoken: "Legs")
    }
    .padding(.horizontal, Spacing.md)
    .background(Color.pp(.background))
}
