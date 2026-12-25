import SwiftUI

/// A set in the review of a finished workout: "Set 1", small after it the heart rate it was
/// logged at, and trailing, its numbers as done in purple, with an arrow where they went over or
/// under the plan. Where the two don't fit side by side the numbers go under. With `open` a tap
/// opens the set, to put it right, its title in the text's own color while it is open
/// (`isExpanded`); VoiceOver reads the row as one element, `spoken`.
public struct ReviewSetRow: View {
    private let title: String
    private let beats: String?
    private let done: String
    private let standings: [PlanStanding]
    private let spoken: String
    private let isExpanded: Bool
    private let open: (() -> Void)?

    /// `beats` is as "126 bpm".
    public init(
        _ title: String,
        beats: String? = nil,
        done: String,
        standings: [PlanStanding] = [],
        spoken: String,
        isExpanded: Bool = false,
        open: (() -> Void)? = nil,
    ) {
        self.title = title
        self.beats = beats
        self.done = done
        self.standings = standings
        self.spoken = spoken
        self.isExpanded = isExpanded
        self.open = open
    }

    public var body: some View {
        if let open {
            Button(action: open) { row }
                .buttonStyle(ReviewSetStyle())
                .accessibilityLabel(spoken)
                .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
                .accessibilityHint(isExpanded ? "Hides its numbers" : "Changes this set")
        } else {
            row
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken)
        }
    }

    private var row: some View {
        LineOrStack(spacing: Spacing.xs) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                Text(AttributedString.monoNumbers(title, font: .ppRowDetailNumber))
                    .font(.ppRowDetail)
                    .foregroundStyle(.pp(isExpanded ? .textPrimary : .textSecondary))
                if let beats {
                    Text(AttributedString.monoNumbers(beats, font: .ppCaptionNumber))
                        .font(.ppCaption)
                        .foregroundStyle(.pp(.textSecondary))
                }
            }
            Text(figures)
                .font(.ppRowDetail)
        }
        .padding(.vertical, Spacing.sm)
        .frame(maxWidth: .infinity, minHeight: Touch.minimum, alignment: .leading)
        .contentShape(.rect)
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
        ReviewSetRow("Set 1", beats: "126 bpm", done: "8 × 135 lb", spoken: "Set 1") { }
        ReviewSetRow(
            "Set 2",
            done: "7 × 145 lb",
            standings: [.more, .less],
            spoken: "Set 2",
        ) { }
    }
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
