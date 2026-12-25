import SwiftUI

/// Two or more choices side by side with one picked, in the app's own colors: its track is
/// a key's fill and its picked part a neutral pill's, where the system's segmented control is a
/// cooler gray than the fill it sits on here. Its corners are a key's, so inset `Spacing.sm` in a
/// row's fill it is concentric with it, and the picked part with the track.
///
/// The pill slides from one part to another in the change's own animation. With `selection` nil
/// none is picked: the pill fades out where it was, and fades in where one is picked next.
/// `part` draws what a choice shows, a word (`SegmentTitle`) or more, given whether it is picked.
struct SegmentedChoice<Value: Hashable, Part: View>: View {
    let label: String
    let values: [Value]
    let selection: Value?
    /// Whether it is in a row's fill, and not on the row's own ground.
    var isInRow = true
    /// One over another, for parts too wide at the accessibility sizes.
    var isStacked = false
    let pick: (Value) -> Void
    @ViewBuilder let part: (_ value: Value, _ isPicked: Bool) -> Part

    @Environment(\.isOnCard) private var isOnCard
    @Namespace private var parts
    @ScaledMetric(relativeTo: .subheadline) private var height: CGFloat = 32

    /// The screen's color in a row's fill, and `well` out of one; on a card, the card's own in a
    /// row's fill there, and the screen's out of one.
    private var track: ColorToken {
        guard isOnCard else { return isInRow ? .background : .well }
        return isInRow ? .surface : .background
    }

    private static var inset: CGFloat {
        Spacing.xxs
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
                    RoundedRectangle(cornerRadius: Radius.key - Self.inset)
                        .fill(.pp(.pillOnSurface))
                        .matchedGeometryEffect(id: selection, in: parts, isSource: false)
                        .transition(.opacity)
                }
            }
            .animation(.fade, value: selection == nil)
        }
        .padding(Self.inset)
        .background(Color.pp(track), in: .rect(cornerRadius: Radius.key))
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
