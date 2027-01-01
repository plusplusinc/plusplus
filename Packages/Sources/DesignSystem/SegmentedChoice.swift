import SwiftUI

/// Two or more choices side by side with one picked, in the app's own colors, where the system's
/// segmented control is a cooler gray than the fill it sits on here. The picked part is lighter
/// than its track in both appearances, as the system's is: in light a white part on a pill's gray;
/// in dark a lighter gray on the screen's color or a pill's. With Increase Contrast on it is
/// outlined, since no fill here stands 3:1 from a pill's gray.
///
/// It is a capsule, and so is its picked part, as the app's other pills are; stacked, where a
/// capsule's ends would cut into its lines, its corners are a key's, and the picked part's
/// concentric with them.
///
/// The pill slides from one part to another in the change's own animation. With `selection` nil
/// none is picked: the pill fades out where it was, and fades in where one is picked next.
/// `part` draws what a choice shows, a word (`SegmentTitle`) or more, given whether it is picked.
struct SegmentedChoice<Value: Hashable, Part: View>: View {
    let label: String
    let values: [Value]
    let selection: Value?
    /// Whether it is in a row's fill, or on the screen itself; in dark its track differs.
    var isInRow = true
    /// One over another, for parts too wide at the accessibility sizes.
    var isStacked = false
    let pick: (Value) -> Void
    @ViewBuilder let part: (_ value: Value, _ isPicked: Bool) -> Part

    @Namespace private var parts
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @ScaledMetric(relativeTo: .subheadline) private var height: CGFloat = 32

    private static var inset: CGFloat {
        Spacing.xxs
    }

    /// The gray of the pills beside it on the screen, and, in light, in a row's fill too, where
    /// the picked part is the white one.
    private var track: ColorToken {
        colorScheme == .dark && isInRow ? .background : .pill
    }

    private var trackShape: AnyShape {
        isStacked ? AnyShape(.rect(cornerRadius: Radius.key)) : AnyShape(.capsule)
    }

    @ViewBuilder private var pill: some View {
        if isStacked {
            pill(in: RoundedRectangle(cornerRadius: Radius.key - Self.inset))
        } else {
            pill(in: Capsule())
        }
    }

    /// Its outline is the shape filled behind it: `strokeBorder` draws a short upright line at each
    /// end of a capsule.
    private func pill(in shape: some InsettableShape) -> some View {
        let isOutlined = contrast == .increased
        return shape
            .inset(by: isOutlined ? 1 : 0)
            .fill(.pp(colorScheme == .light ? .background : .pillOnSurface))
            .background {
                if isOutlined {
                    shape.fill(.pp(.textTertiary))
                }
            }
    }

    var body: some View {
        let layout = isStacked
            ? AnyLayout(VStackLayout(spacing: 0))
            : AnyLayout(HStackLayout(spacing: 0))
        layout {
            ForEach(values, id: \.self) { value in
                let isPicked = value == selection
                Button {
                    pick(value)
                } label: {
                    part(value, isPicked)
                        .frame(maxWidth: .infinity, minHeight: height)
                        .matchedGeometryEffect(id: value, in: parts)
                        // The whole height of the track takes the touch, and the room around it.
                        .contentShape(.rect.inset(by: -Spacing.xs))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isPicked ? .isSelected : [])
            }
        }
        .background {
            ZStack {
                if let selection {
                    pill
                        .matchedGeometryEffect(id: selection, in: parts, isSource: false)
                        .transition(.opacity)
                }
            }
            .animation(.fade, value: selection == nil)
        }
        .padding(Self.inset)
        .background(Color.pp(track), in: trackShape)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

extension SegmentedChoice where Part == SegmentTitle {
    /// A word for each choice, one always picked.
    init(
        label: String,
        choices: [(value: Value, title: String)],
        selection: Binding<Value>,
    ) {
        self.init(
            label: label,
            values: choices.map(\.value),
            selection: selection.wrappedValue,
            pick: { selection.wrappedValue = $0 },
            part: { value, isPicked in
                SegmentTitle(
                    title: choices.first { $0.value == value }?.title ?? "",
                    isPicked: isPicked,
                )
            },
        )
    }
}

/// A `SegmentedChoice` of words, one over another at the accessibility sizes, leading, where
/// they can't be read side by side.
public struct StackingChoice<Value: Hashable>: View {
    private let label: String
    private let choices: [(value: Value, title: String)]
    @Binding private var selection: Value
    private let isInRow: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// `isInRow` is `SegmentedChoice`'s: false for one on the screen itself.
    public init(
        label: String,
        choices: [(value: Value, title: String)],
        selection: Binding<Value>,
        isInRow: Bool = true,
    ) {
        self.label = label
        self.choices = choices
        _selection = selection
        self.isInRow = isInRow
    }

    public var body: some View {
        let isStacked = dynamicTypeSize.isAccessibilitySize
        SegmentedChoice(
            label: label,
            values: choices.map(\.value),
            selection: selection,
            isInRow: isInRow,
            isStacked: isStacked,
            pick: { selection = $0 },
            part: { value, isPicked in
                SegmentTitle(
                    title: choices.first { $0.value == value }?.title ?? "",
                    isPicked: isPicked,
                )
                .padding(.horizontal, isStacked ? Spacing.sm : 0)
                .frame(maxWidth: isStacked ? .infinity : nil, alignment: .leading)
            },
        )
    }
}

/// A choice's one word, which narrows before it is cut.
struct SegmentTitle: View {
    let title: String
    let isPicked: Bool

    var body: some View {
        Text(title)
            .font(.ppRowDetail.weight(.medium))
            .foregroundStyle(.pp(isPicked ? .textPrimary : .textSecondary))
            .lineLimit(1)
            .minimumScaleFactor(SetSteps.shrink)
            .padding(.horizontal, Spacing.xs)
    }
}

/// A choice's name over its numbers, a line for each of `lines`, written in the number font it is
/// given. Numbers too long for their part are set smaller, then wrap. One element to VoiceOver,
/// for a label of its own.
struct SegmentNumbers<Line>: View {
    let title: String
    let lines: [Line]
    let isPicked: Bool
    let text: (_ line: Line, _ number: Font) -> AttributedString

    var body: some View {
        VStack(spacing: Spacing.xxs) {
            Text(title)
                .font(.ppCaption)
                .foregroundStyle(.pp(isPicked ? .textPrimary : .textSecondary))
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                ViewThatFits(in: .horizontal) {
                    Text(text(line, .ppRowTitleNumber))
                        .font(.ppRowTitle)
                        .lineLimit(1)
                    let smaller = Text(text(line, .ppRowDetailNumber.weight(.semibold)))
                        .font(.ppRowDetail.weight(.semibold))
                    smaller
                        .lineLimit(1)
                    smaller
                        .multilineTextAlignment(.center)
                }
            }
        }
        .padding(Spacing.sm)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(.fade, value: isPicked)
        .accessibilityElement(children: .ignore)
    }
}

#Preview {
    @Previewable @State var isVariable = true
    SegmentedChoice(
        label: "Reps",
        choices: [(false, "Constant"), (true, "Variable")],
        selection: $isVariable.animation(.tapChange),
    )
    .padding(Spacing.sm)
    .valueRowFill()
    .padding()
    .background(Color.pp(.background))
}
