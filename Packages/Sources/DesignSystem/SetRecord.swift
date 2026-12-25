import SwiftUI

/// The sets of an exercise as done, only read: plain lines with no fill, which on a sheet means
/// a row to tap (`valueRowFill`), their text in line with those rows'. Each has its name, small
/// after it the heart rate it was logged at, and trailing its numbers in purple, one under
/// another, with an arrow where they went over or under the plan. Where those don't fit side by
/// side, as at the accessibility sizes, each set's numbers go under its name. VoiceOver reads a
/// set as one element, `spoken`.
public struct SetRecord: View {
    public struct Line: Identifiable {
        public let id: Int
        let title: String
        let beats: String?
        let done: String
        let standings: [PlanStanding]
        let spoken: String

        /// `beats` is as "126 bpm".
        public init(
            id: Int,
            title: String,
            beats: String? = nil,
            done: String,
            standings: [PlanStanding] = [],
            spoken: String,
        ) {
            self.id = id
            self.title = title
            self.beats = beats
            self.done = done
            self.standings = standings
            self.spoken = spoken
        }
    }

    private let lines: [Line]

    public init(_ lines: [Line]) {
        self.lines = lines
    }

    private static var spacing: CGFloat { Spacing.sm + Spacing.xs }

    public var body: some View {
        ViewThatFits(in: .horizontal) {
            table
            stack
        }
        .padding(.horizontal, ValueRowFill.inset)
        // With the label's own room under it, as far from the label as from line to line.
        .padding(.top, Self.spacing - Spacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityChildren {
            VStack(spacing: Self.spacing) {
                ForEach(lines) { line in
                    Text(line.spoken)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }

    private var table: some View {
        // The arrows' own column, so the numbers end in line whether or not a set has one.
        let hasArrows = lines.contains { !$0.standings.isEmpty }
        return Grid(
            alignment: .leadingFirstTextBaseline,
            horizontalSpacing: Spacing.sm,
            verticalSpacing: Self.spacing,
        ) {
            ForEach(lines) { line in
                GridRow {
                    title(line)
                    beats(line)
                        .gridColumnAlignment(.trailing)
                    done(line)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    if hasArrows {
                        arrows(line)
                    }
                }
                .lineLimit(1)
            }
        }
    }

    private var stack: some View {
        VStack(alignment: .leading, spacing: Self.spacing) {
            ForEach(lines) { line in
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                            title(line)
                            beats(line)
                        }
                        VStack(alignment: .leading, spacing: 0) {
                            title(line)
                            beats(line)
                        }
                    }
                    // One text, so the arrows follow the last word where the numbers wrap.
                    line.standings.enumerated().reduce(done(line)) { text, standing in
                        // Two of them never part.
                        let joint = standing.offset == 0 ? " " : "\u{2060}"
                        return Text("\(text)\(joint)\(arrow(standing.element))")
                    }
                }
            }
        }
    }

    private func title(_ line: Line) -> some View {
        Text(AttributedString.monoNumbers(line.title, font: .ppRowTitleNumber))
            .font(.ppRowTitle)
            .foregroundStyle(.pp(.textPrimary))
    }

    private func beats(_ line: Line) -> some View {
        Text(AttributedString.monoNumbers(line.beats ?? "", font: .ppCaptionNumber))
            .font(.ppCaption)
            .foregroundStyle(.pp(.textSecondary))
    }

    private func done(_ line: Line) -> Text {
        Text(AttributedString.monoNumbers(line.done, font: .ppRowTitleNumber))
            .font(.ppRowTitle)
            .foregroundStyle(.pp(.done))
    }

    private func arrows(_ line: Line) -> some View {
        HStack(spacing: 0) {
            ForEach(line.standings, id: \.self, content: arrow)
        }
    }

    private func arrow(_ standing: PlanStanding) -> Text {
        Text(standing.arrow)
            .font(.ppRowTitleNumber)
            .foregroundStyle(.pp(standing.color))
    }
}

#Preview {
    SetRecord([
        .init(id: 1, title: "Set 1", beats: "98 bpm", done: "8 × 135 lb", spoken: "Set 1"),
        .init(
            id: 2,
            title: "Set 2",
            beats: "126 bpm",
            done: "10 × 145 lb",
            standings: [.more],
            spoken: "Set 2",
        ),
        .init(
            id: 3,
            title: "Set 3",
            done: "7 × 135 lb",
            standings: [.less],
            spoken: "Set 3",
        ),
    ])
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
