import SwiftUI

/// One set of the current exercise as its line labels it: its numbers in full, "10×35", and as
/// reps alone, "10", where it stands, and whether a tap on it opens it.
public struct SetMark: Equatable {
    public enum State: Equatable {
        case logged
        case current
        case toCome
    }

    public var full: String
    public var short: String
    public var state: State
    /// Whether a tap on it opens its sheet: a logged set, or the one whose turn it is.
    public var opens: Bool
    /// Whether it names the side the set is on, "Left", or "L" where that doesn't fit, in place
    /// of its numbers.
    public var isSide: Bool
    /// How a finished workout's set went against its plan, an arrow after its numbers where it
    /// did.
    public var standing: PlanStanding
    /// Its button as VoiceOver reads it: "Set 1, logged, 8 reps, 35 pounds".
    public var spoken: String

    public init(
        full: String,
        short: String,
        state: State,
        opens: Bool,
        isSide: Bool = false,
        standing: PlanStanding = .same,
        spoken: String = "",
    ) {
        self.full = full
        self.short = short
        self.state = state
        self.opens = opens
        self.isSide = isSide
        self.standing = standing
        self.spoken = spoken
    }
}

extension SetMark {
    /// `numbers` in SF Mono, with its standing's arrow after them.
    func text(_ numbers: String) -> AttributedString {
        var text = AttributedString.monoNumbers(numbers, font: .ppCurrentProgress)
        if standing != .same {
            var arrow = AttributedString("\u{202F}" + standing.arrow)
            arrow.foregroundColor = .pp(standing.color)
            arrow.font = .ppCurrentProgress.weight(.semibold)
            text += arrow
        }
        return text
    }
}

/// The current exercise's sets as a labeled line: its bars (`SetSegments`) and, under each, its
/// label, the set's numbers in SF Mono, where they stay whatever the set's state. Only the
/// color says the state: a logged set's numbers, as done, in `done` purple; any other, the set
/// it is on included, in `textTertiary`, since its bar's green already says it is up and the
/// large numbers beside say them in full (decided 2026-12-15). A change of state changes the
/// label's color in place, on the transaction that turns its bar, as the bar's fill does; a
/// set logged at other numbers than shown changes its text in the same `Text`. Every label
/// reads its numbers in full where all of them fit their bars, else every one reads reps alone
/// (`SetLineLayout`).
///
/// A set done one side at a time has one label under its pair of bars: both sides' numbers where
/// they differ, "10/8×30"; and while it is up, the side it is on, "Left", in the name's color,
/// which nothing else at the default sizes says.
struct SetLine: View {
    let progress: SetProgress
    let marks: [SetMark]
    let isOnSet: Bool

    @ScaledMetric(relativeTo: .subheadline) private var pairsGap = SetSegments.pairsGap
    @Environment(\.captionInPlace) private var captionInPlace

    /// Between two sets' columns, as their bars stand.
    private var gap: CGFloat {
        progress.sidesDone == nil ? Spacing.xs : pairsGap
    }

    var body: some View {
        // While the list crossfades, the labels as the screen has them now, in both copies, so
        // they change in place (`CaptionInPlace`); the bars crossfade with the list, as on the
        // caption line's rows.
        let marks = captionInPlace?.focus.sets ?? marks
        // The caption line's gap under the bars, so the figures stand where they do under it.
        VStack(alignment: .leading, spacing: Spacing.sm) {
            SetSegments(progress: progress, isOnSet: isOnSet)
            SetLineLayout(gap: gap) {
                ForEach(Array(marks.enumerated()), id: \.offset) { _, mark in
                    let color = mark.isSide ? .textPrimary : Self.color(of: mark.state)
                    numbers(mark.text(mark.full), color)
                        .layoutValue(key: SetLineLayout.IsSide.self, value: mark.isSide)
                    numbers(mark.text(mark.short), color)
                }
            }
        }
        .overlay { targets(marks) }
        .accessibilityHidden(true)
    }

    /// Where each set that opens takes a tap, its bar's column wide over its bar and label,
    /// published for `setTargets()`'s buttons, which stand outside the row's own element.
    private func targets(_ marks: [SetMark]) -> some View {
        HStack(spacing: gap) {
            ForEach(Array(marks.enumerated()), id: \.offset) { index, mark in
                Color.clear
                    .frame(maxWidth: .infinity)
                    .setTarget(mark.opens ? .set(index) : nil, spoken: mark.spoken)
            }
        }
    }

    /// A label's color for its set's state: purple once logged, else gray.
    static func color(of state: SetMark.State) -> ColorToken {
        switch state {
        case .logged: .done
        case .current, .toCome: .textTertiary
        }
    }

    /// A way a label may read, at its own width where given room, cut to nothing where given
    /// none.
    private func numbers(_ text: AttributedString, _ color: ColorToken) -> some View {
        Text(text)
            .font(.ppCurrentProgress)
            .foregroundStyle(.pp(color))
            .lineLimit(1)
            .fixedSize()
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            .clipped()
    }
}

/// What a tap on the current exercise opens: a set of its line, by its index there, or one of
/// its large figures, by its index, for the set whose turn it is, or its note, which opens the
/// exercise's sheet with the note being written.
public enum SetTargets: Equatable, Sendable {
    case set(Int)
    case figure(Int)
    case note
}

/// A place on the current exercise that a tap opens, and what VoiceOver calls it and hints.
/// Equatable, so the buttons over it are built again only when a place moves.
struct SetTargetSpot: Equatable {
    let target: SetTargets
    let bounds: Anchor<CGRect>
    let spoken: String
    let hint: String?
}

private struct SetTargetKey: PreferenceKey {
    static let defaultValue: [SetTargetSpot] = []

    static func reduce(value: inout [SetTargetSpot], nextValue: () -> [SetTargetSpot]) {
        value += nextValue()
    }
}

extension View {
    /// Publishes this view's bounds as where `target` takes a tap; nil for none.
    func setTarget(_ target: SetTargets?, spoken: String, hint: String? = nil) -> some View {
        anchorPreference(key: SetTargetKey.self, value: .bounds) { bounds in
            target.map {
                [SetTargetSpot(target: $0, bounds: bounds, spoken: spoken, hint: hint)]
            } ?? []
        }
    }

    /// Over a row, a button for each place on its current exercise that opens a set's sheet
    /// (`openSet`): each set of its line that opens, as wide as its bar's column, and each large
    /// figure. Each at least `Touch.minimum` tall, and its own VoiceOver element after the
    /// row's, whose children it ignores: "Set 1, logged, 8 reps, 35 pounds"; "10 reps", which
    /// changes this set. They sit over the row's own tap, which opens the exercise's sheet from
    /// anywhere else on it.
    public func setTargets() -> some View {
        modifier(SetTargetButtons())
    }
}

private struct SetTargetButtons: ViewModifier {
    @Environment(\.openSet) private var openSet

    func body(content: Content) -> some View {
        content.overlayPreferenceValue(SetTargetKey.self) { spots in
            if let openSet {
                GeometryReader { proxy in
                    ForEach(
                        Array(Self.joined(spots, proxy).enumerated()),
                        id: \.offset,
                    ) { _, item in
                        let (spot, rect) = item
                        let height = max(rect.height, Touch.minimum)
                        Button { openSet(spot.target) } label: {
                            Color.clear.contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .frame(width: rect.width, height: height)
                        // The note grows only down, toward the sets' targets drawn over it:
                        // grown up, it took taps on the name, which open the plain sheet.
                        .position(
                            x: rect.midX,
                            y: spot.target == .note ? rect.minY + height / 2 : rect.midY,
                        )
                        .accessibilityLabel(spot.spoken)
                        .accessibilityHint(spot.hint ?? "")
                    }
                }
            }
        }
    }

    /// Each target once, in order, over the union of every place that publishes it: a figure
    /// whose number and unit are laid out apart, one over the other, is one button over both.
    private static func joined(
        _ spots: [SetTargetSpot],
        _ proxy: GeometryProxy,
    ) -> [(SetTargetSpot, CGRect)] {
        var joined: [(SetTargetSpot, CGRect)] = []
        for spot in spots {
            let rect = proxy[spot.bounds]
            if let index = joined.firstIndex(where: { $0.0.target == spot.target }) {
                joined[index].1 = joined[index].1.union(rect)
            } else {
                joined.append((spot, rect))
            }
        }
        return joined
    }
}

/// Opens a set's sheet from a tap on the current exercise's line or figures. Equal by the row
/// it opens for, so a redraw with a new closure for the same row changes nothing that reads it.
public struct SetOpener: Equatable {
    let row: UUID
    let open: (SetTargets) -> Void

    public init(row: UUID, open: @escaping (SetTargets) -> Void) {
        self.row = row
        self.open = open
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.row == rhs.row
    }

    func callAsFunction(_ target: SetTargets) {
        open(target)
    }
}

extension EnvironmentValues {
    /// Where a tap on the current exercise's line or figures goes; nil where nothing opens, as
    /// out of a workout.
    @Entry public var openSet: SetOpener?
}

/// Lays out a set line's labels, two subviews a set (its numbers in full, as reps alone), each
/// set in its bar's column: `gap` apart, equal widths, as `SetSegments` draws them. It measures
/// every label's own width against the column: the full numbers where all fit with room to
/// spare before their neighbors (`labelGap`), else the reps alone where they fit. What it
/// doesn't draw it gives no room, where its clip leaves nothing. Decided in the pass that
/// places them, from the text as laid out. A side's word, "Left" (`IsSide`), fits or not on its
/// own, so the other labels read the same on either side.
struct SetLineLayout: Layout {
    /// Marks a set's first subview where it names the side the set is on.
    struct IsSide: LayoutValueKey {
        static let defaultValue = false
    }

    var gap: CGFloat

    /// The least room between a label in full and the next column's, so "10×35" never reads
    /// into its neighbor.
    static let labelGap = Spacing.sm

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let height = subviews.map { $0.sizeThatFits(.unspecified).height }.max() ?? 0
        return CGSize(width: proposal.width ?? 0, height: height)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        let count = subviews.count / 2
        guard count > 0 else { return }
        let column = max((bounds.width - gap * CGFloat(count - 1)) / CGFloat(count), 0)
        let shown = Self.shown(
            widths: subviews.map { $0.sizeThatFits(.unspecified).width },
            column: column,
            gap: gap,
            side: (0 ..< count).first { subviews[$0 * 2][IsSide.self] },
        )
        let none = ProposedViewSize(width: 0, height: nil)
        let room = ProposedViewSize(width: column, height: nil)
        for set in 0 ..< count {
            let origin = CGPoint(x: bounds.minX + CGFloat(set) * (column + gap), y: bounds.minY)
            for part in 0 ..< 2 {
                let index = set * 2 + part
                subviews[index].place(at: origin, proposal: shown[index] ? room : none)
            }
        }
    }

    /// Which of the labels' readings get room, from their widths, two a set (full, reps
    /// alone), against a column's, columns `gap` apart: every set's full numbers where each
    /// leaves `labelGap` before the next column's start, else each one's reps alone where it
    /// fits. The set at `side` names its side: its word where that fits its column, else its
    /// letter.
    static func shown(
        widths: [CGFloat],
        column: CGFloat,
        gap: CGFloat,
        side: Int? = nil,
    ) -> [Bool] {
        let count = widths.count / 2
        let full = (0 ..< count).allSatisfy {
            $0 == side || widths[$0 * 2] + labelGap <= column + gap
        }
        return (0 ..< count).flatMap { set in
            let isFull = set == side ? widths[set * 2] <= column : full
            return [isFull, !isFull && widths[set * 2 + 1] <= column]
        }
    }
}

#Preview {
    // Each set at `reps` × `weight`, the first `done` logged, the next current.
    let marks = { (reps: [Int], weight: Int, done: Int) in
        reps.enumerated().map { index, reps in
            SetMark(
                full: "\(reps)×\(weight)",
                short: "\(reps)",
                state: index < done ? .logged : index == done ? .current : .toCome,
                opens: index <= done,
            )
        }
    }
    VStack(alignment: .leading, spacing: Spacing.lg) {
        SetLine(
            progress: SetProgress(done: 1, total: 3, spoken: ""),
            marks: marks([10, 10, 10], 35, 1),
            isOnSet: true,
        )
        SetLine(
            progress: SetProgress(done: 4, total: 6, spoken: ""),
            marks: marks([10, 10, 10, 9, 10, 10], 135, 4),
            isOnSet: true,
        )
        SetLine(
            progress: SetProgress(done: 2, total: 3, spoken: ""),
            marks: marks([10, 8, 10], 35, 2),
            isOnSet: false,
        )
    }
    .padding()
    .background(Color.pp(.background))
}
