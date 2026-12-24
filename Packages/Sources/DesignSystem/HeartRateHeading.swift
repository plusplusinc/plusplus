import SwiftUI

/// The line over the chart: what is picked out in it, always one height.
struct HeartRateHeading: View {
    let picked: HeartRateTrace.Mark?
    let lit: HeartRateTrace.Exercise?
    /// Whether the screen is one exercise's, named in its title and not again here.
    let isOneExercise: Bool

    /// The key's dot, as large as its words make it.
    @ScaledMetric(relativeTo: .caption) private var keyDot: CGFloat = 8
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .leading) {
            // Unseen, for the tallest line's height.
            line(Self.title, detail: "0", isKey: true)
                .hidden()
            if let picked {
                // A new view for each set, at once, to keep up with the finger: one kept showed
                // the next one's words in the last one's places for a frame.
                line(
                    isOneExercise ? Self.title : name(picked.name),
                    after: ", \(picked.set)",
                    detail: picked.detail,
                )
                .id(picked.id)
                .transition(.identity)
            } else if let lit {
                line(isOneExercise ? Self.title : name(lit.name), detail: lit.detail)
                    .id(lit.id)
                    .transition(.opacity)
            } else {
                line(Self.title, detail: "Set done", isKey: true)
                    .transition(.opacity)
            }
        }
        .foregroundStyle(.pp(.textPrimary))
        .lineLimit(1)
        .animation(reduceMotion || picked != nil ? nil : .fade, value: lit?.id)
        // Under a finger at once, whatever scrolls the list to its row.
        .transaction(value: picked?.id) { $0.animation = nil }
    }

    private static var title: Text {
        Text("Heart rate").font(.ppPrimaryKey)
    }

    private func name(_ name: String) -> Text {
        Text(name).font(.ppRowTitle)
    }

    private func line(
        _ title: Text,
        after: String = "",
        detail: String,
        isKey: Bool = false,
    ) -> some View {
        let isStacked = dynamicTypeSize.isAccessibilitySize
        let layout = isStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xxs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.sm))
        return layout {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                title
                    .truncationMode(.tail)
                if !after.isEmpty {
                    Text(AttributedString.monoNumbers(after, font: .ppRowDetailNumber))
                        .font(.ppRowDetail)
                        .layoutPriority(1)
                }
            }
            if !isStacked {
                Spacer(minLength: 0)
            }
            HStack(spacing: Spacing.xs) {
                if isKey {
                    Circle()
                        .fill(.pp(.done))
                        .frame(width: keyDot, height: keyDot)
                }
                Text(AttributedString.monoNumbers(detail, font: .ppCaptionNumber))
                    .font(.ppCaption)
                    .foregroundStyle(.pp(.textSecondary))
                    .minimumScaleFactor(0.6)
            }
            .layoutPriority(2)
        }
    }
}
