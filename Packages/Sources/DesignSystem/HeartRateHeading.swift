import SwiftUI

/// The words over the chart: what is picked out in it. A name too long to sit beside its figures
/// takes two lines, and where any of the workout's would, the heading always has room for two, so
/// it is one height whatever it says.
struct HeartRateHeading: View {
    let trace: HeartRateTrace
    let picked: HeartRateTrace.Mark?
    let lit: HeartRateTrace.Exercise?
    /// Whether the screen is one exercise's, named in its title and not again here.
    let isOneExercise: Bool

    /// The key's dot, as large as its words make it.
    @ScaledMetric(relativeTo: .caption) private var keyDot: CGFloat = 8
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            // Unseen, for the tallest one's height.
            line(Self.title, detail: "0", isKey: true)
                .hidden()
            if !isOneExercise {
                ForEach(trace.exercises) { exercise in
                    line(name(exercise.name), detail: exercise.detail)
                        .hidden()
                    // A set's figures are narrower, and leave the name wider.
                    if let mark = trace.marks.first(where: { $0.exercise == exercise.id }) {
                        line(name(mark.name), detail: mark.detail)
                            .hidden()
                    }
                }
            }
            if let picked {
                // A new view for each set, at once, to keep up with the finger: one kept showed
                // the next one's words in the last one's places for a frame.
                line(isOneExercise ? Self.title : name(picked.name), detail: picked.detail)
                    .id(picked.id)
                    .transition(.identity)
            } else if let lit {
                line(isOneExercise ? Self.title : name(lit.name), detail: lit.detail)
                    .id(lit.id)
                    .transition(.opacity)
            } else {
                line(
                    Self.title,
                    detail: trace.atRest ?? "Set done",
                    isKey: trace.atRest == nil,
                )
                .transition(.opacity)
            }
        }
        .foregroundStyle(.pp(.textPrimary))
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
        detail: String,
        isKey: Bool = false,
    ) -> some View {
        let isStacked = dynamicTypeSize.isAccessibilitySize
        let layout = isStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xxs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.sm))
        return layout {
            title
                // At the accessibility sizes the chart scrolls away with the page, which has room.
                .lineLimit(isStacked ? nil : 2)
                // One longer than two lines, a little smaller rather than cut.
                .minimumScaleFactor(0.75)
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
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .layoutPriority(1)
        }
    }
}
