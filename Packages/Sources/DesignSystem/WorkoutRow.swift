import SwiftUI

/// A workout's row on the Workouts list: its name, wrapping, with its length trailing
/// (`NameAndLength`); under it its shape. The muscles are a bar of segments (`SegmentedBar`) in
/// `barShare` of the row's width, as long as `fill` of that, with each group's word under the start
/// of its segment, or
/// just after the word before when the segment is short; the kind trails level with the bar
/// and the equipment level with the words, as many pieces as fit and "+N" for the rest. With no
/// shape, the name alone. At the accessibility sizes, one column: the name, the bar across the
/// width, the words wrapping, then the length, kind, and every piece of equipment. Last, given
/// one, a line of its own at the leading edge saying when the workout is next (`Next`), whose
/// words roll to new ones as they change (`rollsWords(on:)`).
///
/// VoiceOver reads it as one element, by the name; the caller gives the rest as its value.
public struct WorkoutRow: View {
    private let name: String
    private let shape: Shape?
    private let next: Next?
    private let isNameOneLine: Bool
    private let columnInset: CGFloat
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// What the row shows of a workout's shape, as plain words and shares.
    public struct Shape {
        public let length: String
        public let kind: String
        public let equipment: [String]
        /// The muscles named, most first, each with its share of the workout.
        public let segments: [(word: String, share: Double)]
        /// The share of each muscle past those named, most first: each draws its own segment,
        /// in the "+N" shade, and one word, "+N", reads under the first of them.
        public let more: [Double]
        /// How much of the bar's column the bar fills, 0 to 1.
        public let fill: Double

        public init(
            length: String,
            kind: String,
            equipment: [String],
            segments: [(word: String, share: Double)],
            more: [Double] = [],
            fill: Double,
        ) {
            self.length = length
            self.kind = kind
            self.equipment = equipment
            self.segments = segments
            self.more = more
            self.fill = fill
        }

        var shares: [Double] {
            segments.map(\.share) + more
        }

        /// A word per named segment, then "+N" under the first of the rest's; `SegmentWords`
        /// places the words in order, so the rest's later segments go unworded.
        var words: [String] {
            segments.map(\.word) + (more.isEmpty ? [] : ["+\(more.count)"])
        }

        /// The muscle words as they may read, most named first: `words`, then each fewer named
        /// with the rest counted into "+N", down to the first alone. The row names fewer so
        /// that a piece of equipment can be named beside them (`ShapeLines`).
        var wordCandidates: [[String]] {
            (1 ... max(segments.count, 1)).reversed().map { named in
                let rest = more.count + segments.count - named
                return segments.prefix(named).map(\.word) + (rest > 0 ? ["+\(rest)"] : [])
            }
        }

        /// The shortest the equipment reads with a piece still named: the first piece and
        /// "+N" for the rest; "No equipment" for none.
        var equipmentFloor: String {
            equipmentCandidates.dropLast(equipment.isEmpty ? 0 : 1).last ?? "No equipment"
        }

        /// The equipment as it may read, longest first: every piece, then each fewer with "+N"
        /// for the rest, down to "+N" alone, so the line never truncates a piece's name; "No
        /// equipment" for none. "+N" alone is the last resort, for a first piece too long to
        /// fit beside even one muscle word.
        var equipmentCandidates: [String] {
            guard !equipment.isEmpty else { return ["No equipment"] }
            let all = [equipment.joined(separator: ", ")]
            let shorter = (1 ..< equipment.count).reversed().map { shown in
                equipment.prefix(shown).joined(separator: ", ") + " +\(equipment.count - shown)"
            }
            return all + shorter + ["+\(equipment.count)"]
        }
    }

    /// The share of the row's width the bar's column takes.
    nonisolated static let barShare: CGFloat = 0.58

    /// When a workout comes up next, on its own line under the rest, at its leading edge.
    public enum Next: Hashable, Sendable {
        /// Up now, in green: "Today", with its time where one is given: "Today, 6:00 PM".
        case up(String, at: String? = nil)
        /// A day to come, in gray: "Thursday", "Next Wednesday", "Wednesday, Dec 16", with its
        /// time as `up`'s.
        case coming(String, at: String? = nil)
        /// In no routine's schedule, in the same gray.
        case notScheduled
        /// Finished today, in purple, as what's done is: "Done today".
        case doneToday

        var words: String {
            switch self {
            case let .up(words, _), let .coming(words, _): words
            case .notScheduled: "Not scheduled"
            case .doneToday: "Done today"
            }
        }

        /// Its words, and its time after them, the time's numbers in SF Mono.
        var text: AttributedString {
            switch self {
            case let .up(words, time?), let .coming(words, time?):
                AttributedString(words)
                    + .monoNumbers(", \(time)", font: .ppRowDetailNumber.weight(weight))
            default: AttributedString(words)
            }
        }

        var color: ColorToken {
            switch self {
            case .up: .accentThin
            case .coming, .notScheduled: .textSecondary
            case .doneToday: .done
            }
        }

        /// "Today" is semibold, so its green holds at the detail's size on white and gray.
        var weight: Font.Weight {
            switch self {
            case .up: .semibold
            case .coming, .notScheduled, .doneToday: .regular
            }
        }
    }

    /// A row of `name` and its `shape`, and under it, given one, when it is `next`.
    /// `isNameOneLine` keeps the name to a line, cut with an ellipsis, short of the accessibility
    /// sizes, so a change in the row's width never rewraps it (Routine's). `columnInset` is how
    /// much wider the row is than the width its bar's column is a share of: a row that grows by
    /// as much as its inset keeps its column, so its bar and words move with its leading edge
    /// as one, and changed in an animation, it moves on every frame with the row's width.
    public init(
        _ name: String,
        shape: Shape? = nil,
        next: Next? = nil,
        isNameOneLine: Bool = false,
        columnInset: CGFloat = 0,
    ) {
        self.name = name
        self.shape = shape
        self.next = next
        self.isNameOneLine = isNameOneLine
        self.columnInset = columnInset
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            if dynamicTypeSize.isAccessibilitySize {
                nameText
                shape.map(stacked)
            } else {
                NameAndLength(length: shape?.length) { nameText }
                shape.map(lines)
            }
            next.map { next in
                // The words roll to new ones, whole, their color with them, at a day's tap, a
                // finish, or as a new order moves the row.
                ZStack(alignment: .leading) {
                    Text(next.text)
                        .font(.ppRowDetail.weight(next.weight))
                        .foregroundStyle(.pp(next.color))
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                        .rollsWords(on: next, reduceMotion: reduceMotion)
                }
                // In its own line, as a counter turns: never over the words above. The row's
                // width, so a longer going word isn't cut at the shorter one's end.
                .frame(maxWidth: .infinity, alignment: .leading)
                .clipped()
                // Comes and goes with the routine's first day or its last, fading as the
                // row's room opens or closes, on the change's own animation.
                .transition(.opacity)
            }
        }
        .padding(.vertical, Spacing.md)
        .contentShape(.rect)
    }

    private var nameText: some View {
        Text(name)
            .font(.ppWorkoutName)
            .foregroundStyle(.pp(.textPrimary))
            .multilineTextAlignment(.leading)
            .lineLimit(isNameOneLine && !dynamicTypeSize.isAccessibilitySize ? 1 : nil)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func detail(_ text: String) -> some View {
        Text(AttributedString.monoNumbers(text, font: .ppRowDetailNumber))
            .font(.ppRowDetail)
            .foregroundStyle(.pp(.textSecondary))
            .lineLimit(1)
    }

    private func words(_ words: [String]) -> some View {
        ForEach(Array(words.enumerated()), id: \.offset) { index, word in
            Text(AttributedString.monoNumbers(word, font: .ppRowDetailNumber))
                .font(.ppRowDetail)
                .foregroundStyle(.pp(index == 0 ? .textPrimary : .textSecondary))
                .lineLimit(1)
                .fixedSize()
        }
    }

    private func lines(_ shape: Shape) -> some View {
        ShapeLines(columnInset: columnInset) {
            SegmentedBar(shares: shape.shares, fill: shape.fill)
            detail(shape.kind)
            ViewThatFits(in: .horizontal) {
                ForEach(shape.equipmentCandidates, id: \.self, content: detail)
            }
            // Measured, never drawn: the room a named piece of equipment needs.
            detail(shape.equipmentFloor).fixedSize().hidden()
            // Every way the words may read; the layout draws one and gives the rest no room,
            // where the clip leaves nothing of them. VoiceOver, where a row reads its parts,
            // hears every muscle named.
            ForEach(Array(shape.wordCandidates.enumerated()), id: \.offset) { index, candidate in
                SegmentWords(shares: shape.shares, fill: shape.fill) {
                    words(candidate)
                }
                .clipped()
                .accessibilityHidden(index > 0)
            }
        }
    }

    private func stacked(_ shape: Shape) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            SegmentedBar(shares: shape.shares, fill: shape.fill)
            FlowLayout(spacing: Spacing.sm) {
                words(shape.words)
            }
            LengthText(shape.length)
            Text(shape.kind)
            Text(shape.equipment.isEmpty ? "No equipment" : shape.equipment.joined(separator: ", "))
        }
        .font(.ppRowDetail)
        .foregroundStyle(.pp(.textSecondary))
    }
}

/// The row's two shape lines: the bar in the column and the kind trailing level with it; the
/// muscle words in the column and the equipment trailing level with them, in the width the
/// words leave. Its subviews are the bar, the kind, the equipment, the equipment's floor
/// (measured, hidden), then each way the words may read, most named first: it draws the
/// first that leaves the floor its room, so a piece of equipment is named wherever one can
/// be, and gives the others `SegmentWords.noRoom`. The column is `WorkoutRow.barShare` of the width
/// less `columnInset`, which
/// animates, so a row whose width and inset change together in one animation keeps its column
/// on every frame.
private struct ShapeLines: Layout {
    var columnInset: CGFloat

    var animatableData: CGFloat {
        get { columnInset }
        set { columnInset = newValue }
    }

    /// Between the column's content and what trails it.
    private let gap = Spacing.md
    /// Between the bar and the words under it.
    private let lineGap = Spacing.xs

    private struct Measured {
        let column: CGFloat
        let bar: CGSize
        let kind: CGSize
        /// Which of the ways the words may read is drawn, an index into `subviews[4...]`.
        let chosen: Int
        let words: CGSize
        let equipment: CGSize
    }

    private func measure(_ width: CGFloat, _ subviews: Subviews) -> Measured {
        let column = (max(0, width - columnInset) * WorkoutRow.barShare).rounded()
        let bar = subviews[0].sizeThatFits(ProposedViewSize(width: column, height: nil))
        let kind = subviews[1].sizeThatFits(ProposedViewSize(
            width: width - column - gap,
            height: nil,
        ))
        // The words name as many muscles as leave a named piece of equipment its room; where
        // none does, the fewest.
        let floor = subviews[3].sizeThatFits(.unspecified).width
        let candidates = subviews.indices.dropFirst(4).map {
            subviews[$0].sizeThatFits(ProposedViewSize(width: column, height: nil))
        }
        let chosen = candidates.firstIndex { $0.width + gap + floor <= width }
            ?? max(0, candidates.count - 1)
        let words = candidates.isEmpty ? .zero : candidates[chosen]
        let room = max(0, width - words.width - gap)
        let equipment = subviews[2].sizeThatFits(ProposedViewSize(width: room, height: nil))
        return Measured(
            column: column,
            bar: bar,
            kind: kind,
            chosen: chosen,
            words: words,
            equipment: equipment,
        )
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        let size = measure(width, subviews)
        let first = max(size.bar.height, size.kind.height)
        let second = max(size.words.height, size.equipment.height)
        return CGSize(width: width, height: first + lineGap + second)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        let size = measure(bounds.width, subviews)
        let first = max(size.bar.height, size.kind.height)
        let second = max(size.words.height, size.equipment.height)
        subviews[0].place(
            at: CGPoint(x: bounds.minX, y: bounds.minY + first / 2),
            anchor: .leading,
            proposal: ProposedViewSize(width: size.column, height: size.bar.height),
        )
        subviews[1].place(
            at: CGPoint(x: bounds.maxX, y: bounds.minY + first / 2),
            anchor: .trailing,
            proposal: ProposedViewSize(size.kind),
        )
        let wordsTop = bounds.minY + first + lineGap + second / 2
        for (index, at) in subviews.indices.dropFirst(4).enumerated() {
            subviews[at].place(
                at: CGPoint(x: bounds.minX, y: wordsTop),
                anchor: .leading,
                proposal: index == size.chosen
                    ? ProposedViewSize(width: size.column, height: nil)
                    : SegmentWords.noRoom,
            )
        }
        subviews[3].place(at: bounds.origin, proposal: .unspecified)
        subviews[2].place(
            at: CGPoint(x: bounds.maxX, y: wordsTop),
            anchor: .trailing,
            proposal: ProposedViewSize(
                width: max(0, bounds.width - size.words.width - gap),
                height: nil,
            ),
        )
    }
}

#Preview {
    ScrollView {
        VStack(spacing: 0) {
            WorkoutRow("Legs and balance", shape: .init(
                length: "35 min",
                kind: "Strength",
                equipment: ["Dumbbells", "Balance board"],
                segments: [("Legs", 0.7), ("Core", 0.3)],
                fill: 35.0 / 75,
            ))
            WorkoutRow("Full body", shape: .init(
                length: "75 min",
                kind: "Strength",
                equipment: ["Barbell", "Dumbbells", "Bench", "Pull-up bar"],
                segments: [("Chest", 0.25), ("Back", 0.25), ("Legs", 0.2)],
                more: [0.2, 0.1],
                fill: 1,
            ))
            WorkoutRow("Morning stretch", shape: .init(
                length: "10 min",
                kind: "Mobility",
                equipment: [],
                segments: [("Legs", 0.6), ("Back", 0.4)],
                fill: 10.0 / 75,
            ))
            WorkoutRow("New workout")
        }
        .padding(.horizontal, Spacing.md)
    }
    .background(Color.pp(.background))
}
