import SwiftUI

/// A set in the review of a finished workout: "Set 1", and trailing, its numbers as done in
/// purple, with an arrow where they went over or under the plan, and the plan's own under them in
/// gray. Where the two don't fit side by side the numbers go under. With `open` a tap opens the
/// set, to put it right, its title in the text's own color while it is open (`isExpanded`);
/// VoiceOver reads the row as one element, `spoken`.
public struct ReviewSetRow: View {
    private let title: String
    private let done: String
    private let planned: String?
    private let standings: [PlanStanding]
    private let spoken: String
    private let isExpanded: Bool
    private let open: (() -> Void)?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(
        _ title: String,
        done: String,
        planned: String? = nil,
        standings: [PlanStanding] = [],
        spoken: String,
        isExpanded: Bool = false,
        open: (() -> Void)? = nil,
    ) {
        self.title = title
        self.done = done
        self.planned = planned
        self.standings = standings
        self.spoken = spoken
        self.isExpanded = isExpanded
        self.open = open
    }

    public var body: some View {
        if let open {
            Button(action: open) { row }
                .buttonStyle(ReviewSetStyle())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken)
                .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
                .accessibilityHint(isExpanded ? "Hides its numbers" : "Changes this set")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction(.default, open)
        } else {
            row
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken)
        }
    }

    private var row: some View {
        LineOrStack(spacing: Spacing.xs) {
            Text(AttributedString.monoNumbers(title, font: .ppRowDetailNumber))
                .font(.ppRowDetail)
                .foregroundStyle(.pp(isExpanded ? .textPrimary : .textSecondary))
            VStack(alignment: figuresAlignment, spacing: Spacing.xs) {
                Text(figures)
                    .font(.ppRowDetail)
                if let planned {
                    Text(AttributedString.monoNumbers(
                        "Planned \(planned)",
                        font: .ppCaptionNumber,
                    ))
                    .font(.ppCaption)
                    .foregroundStyle(.pp(.textSecondary))
                }
            }
        }
        .padding(.vertical, Spacing.sm)
        .frame(maxWidth: .infinity, minHeight: Touch.minimum, alignment: .leading)
        .contentShape(.rect)
    }

    /// Trailing at the screen's edge, leading once the text is large enough to put them under.
    private var figuresAlignment: HorizontalAlignment {
        dynamicTypeSize.isAccessibilitySize ? .leading : .trailing
    }

    private var figures: AttributedString {
        var figures = AttributedString.monoNumbers(done, font: .ppRowDetailNumber)
        figures.foregroundColor = .pp(.done)
        for standing in standings {
            var arrow = AttributedString(standing.arrow)
            arrow.foregroundColor = .pp(standing.color)
            arrow.font = .ppRowDetailNumber.weight(.semibold)
            figures += arrow
        }
        return figures
    }
}

private struct ReviewSetStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .keyPress(isPressed: configuration.isPressed)
    }
}

#Preview {
    VStack(spacing: 0) {
        ReviewSetRow("Set 1", done: "8 × 135 lb", spoken: "Set 1") { }
        ReviewSetRow(
            "Set 2",
            done: "7 × 145 lb",
            planned: "8 × 135 lb",
            standings: [.more, .less],
            spoken: "Set 2",
        ) { }
    }
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
