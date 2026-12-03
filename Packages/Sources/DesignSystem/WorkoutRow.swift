import SwiftUI

/// A workout's row on the Workouts list: its name, wrapping, with its length trailing; under it
/// its shape. The muscles are a bar of segments (`SegmentedBar`) in `barShare` of the row's
/// width, as long as `fill` of that, with each group's word under the start of its segment, or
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

        /// The equipment's tags as they may read on one line, longest first: every piece, then
        /// each fewer with "+N" for the rest, down to "+N" alone, so the line never cuts a
        /// piece's name; none for a workout that needs none, which reads "No equipment".
        var equipmentCandidates: [[String]] {
            guard !equipment.isEmpty else { return [] }
            let shorter = (1 ..< equipment.count).reversed().map { shown in
                Array(equipment.prefix(shown)) + ["+\(equipment.count - shown)"]
            }
            return [equipment] + shorter + [["+\(equipment.count)"]]
        }
    }

    /// The share of the row's width the bar's column takes.
    nonisolated static let barShare: CGFloat = 0.58

    /// When a workout comes up next, on its own line under the rest, at its leading edge.
    public enum Next: Hashable, Sendable {
        /// Up now, in green: "Today".
        case up(String)
        /// A day to come, in gray: "Thursday", "Next Wednesday", "Wednesday, Dec 16".
        case coming(String)
        /// In no routine's schedule, a step quieter.
        case notScheduled
        /// Finished today, in purple, as what's done is: "Done today".
        case doneToday

        var words: String {
            switch self {
            case let .up(words), let .coming(words): words
            case .notScheduled: "Not scheduled"
            case .doneToday: "Done today"
            }
        }

        var color: ColorToken {
            switch self {
            case .up: .accent
            case .coming: .textSecondary
            case .notScheduled: .textTertiary
            case .doneToday: .done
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
                HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                    nameText
                    shape.map { lengthText($0.length) }
                }
                shape.map(lines)
            }
            next.map { next in
                // The words roll to new ones, whole, their color with them, at a day's tap, a
                // finish, or as a new order moves the row.
                ZStack(alignment: .leading) {
                    Text(next.words)
                        .font(.ppRowDetail)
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

    private func lengthText(_ length: String) -> some View {
        Text(AttributedString.monoNumbers(length, font: .ppWorkoutLengthNumber))
            .font(.ppWorkoutLength)
            .foregroundStyle(.pp(.textPrimary))
            .fixedSize()
    }

    private func detail(_ text: String) -> some View {
        Text(AttributedString.monoNumbers(text, font: .ppRowDetailNumber))
            .font(.ppRowDetail)
            .foregroundStyle(.pp(.textSecondary))
            .lineLimit(1)
    }

    private func words(_ shape: Shape) -> some View {
        ForEach(Array(shape.words.enumerated()), id: \.offset) { index, word in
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
            SegmentWords(shares: shape.shares, fill: shape.fill) {
                words(shape)
            }
            if shape.equipment.isEmpty {
                detail("No equipment")
            } else {
                ViewThatFits(in: .horizontal) {
                    ForEach(shape.equipmentCandidates, id: \.self, content: tagLine)
                }
            }
        }
    }

    /// Tags on one line, as the workout screen draws a workout's equipment (`Tags`).
    private func tagLine(_ labels: [String]) -> some View {
        HStack(spacing: Spacing.xs) {
            ForEach(labels, id: \.self, content: TagLabel.init)
        }
        .fixedSize()
    }

    private func stacked(_ shape: Shape) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            SegmentedBar(shares: shape.shares, fill: shape.fill)
            FlowLayout(spacing: Spacing.sm) {
                words(shape)
            }
            Text(AttributedString.monoNumbers(shape.length, font: .ppWorkoutLengthNumber))
                .font(.ppWorkoutLength)
                .foregroundStyle(.pp(.textPrimary))
            Text(shape.kind)
            if shape.equipment.isEmpty {
                Text("No equipment")
            } else {
                Tags(shape.equipment)
            }
        }
        .font(.ppRowDetail)
        .foregroundStyle(.pp(.textSecondary))
    }
}

/// The row's two shape lines: the bar in the column and the kind trailing level with it; the
/// muscle words in the column and the equipment trailing level with them, in the width the
/// words leave. The column is `WorkoutRow.barShare` of the width less `columnInset`, which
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
        let words = subviews[2].sizeThatFits(ProposedViewSize(width: column, height: nil))
        let room = max(0, width - words.width - gap)
        let equipment = subviews[3].sizeThatFits(ProposedViewSize(width: room, height: nil))
        return Measured(column: column, bar: bar, kind: kind, words: words, equipment: equipment)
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
        subviews[2].place(
            at: CGPoint(x: bounds.minX, y: wordsTop),
            anchor: .leading,
            proposal: ProposedViewSize(width: size.column, height: nil),
        )
        subviews[3].place(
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
                kind: "Stretching",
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
