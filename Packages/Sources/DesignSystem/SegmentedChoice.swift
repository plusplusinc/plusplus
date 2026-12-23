import SwiftUI

/// Two or more choices side by side with one always picked, in the app's own colors: its track is
/// a key's fill and its picked part a neutral pill's, where the system's segmented control is a
/// cooler gray than the fill it sits on here. Its corners are a key's, so inset `Spacing.sm` in a
/// row's fill it is concentric with it, and the picked part with the track.
struct SegmentedChoice<Value: Hashable>: View {
    let label: String
    let choices: [(value: Value, title: String)]
    @Binding var selection: Value

    @Namespace private var parts
    @ScaledMetric(relativeTo: .subheadline) private var height: CGFloat = 32

    private static var inset: CGFloat {
        Spacing.xxs
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(choices, id: \.value) { choice in
                let isPicked = choice.value == selection
                Button {
                    selection = choice.value
                } label: {
                    Text(choice.title)
                        .font(.ppRowDetail.weight(.medium))
                        .foregroundStyle(.pp(isPicked ? .textPrimary : .textSecondary))
                        .lineLimit(1)
                        .minimumScaleFactor(SetSteps.shrink)
                        .padding(.horizontal, Spacing.xs)
                        .frame(maxWidth: .infinity, minHeight: height)
                        .matchedGeometryEffect(id: choice.value, in: parts)
                        // The whole height of the track takes the touch, and the room around it.
                        .contentShape(.rect.inset(by: -Spacing.xs))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isPicked ? .isSelected : [])
            }
        }
        .background {
            RoundedRectangle(cornerRadius: Radius.key - Self.inset)
                .fill(.pp(.pillOnSurface))
                .matchedGeometryEffect(id: selection, in: parts, isSource: false)
        }
        .padding(Self.inset)
        .background(Color.pp(.background), in: .rect(cornerRadius: Radius.key))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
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
