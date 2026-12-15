import SwiftUI

/// One set of the current exercise as its line labels it: its numbers in full, "10×35", and as
/// reps alone, "10", its name, "Set 2", where it stands, and whether a tap on it opens it.
public struct SetMark: Equatable {
    public enum State: Equatable {
        case logged
        case current
        case toCome
    }

    public var full: String
    public var short: String
    public var name: String
    public var state: State
    /// Whether a tap on it opens its sheet: a logged set, or the one whose turn it is.
    public var opens: Bool
    /// Its button as VoiceOver reads it: "Set 1, logged, 8 reps, 35 pounds".
    public var spoken: String

    public init(
        full: String,
        short: String,
        name: String,
        state: State,
        opens: Bool,
        spoken: String = "",
    ) {
        self.full = full
        self.short = short
        self.name = name
        self.state = state
        self.opens = opens
        self.spoken = spoken
    }
}

/// The current exercise's sets as a labeled line: its bars (`SetSegments`) and, under each, its
/// label. A logged set's label is its numbers as done, in `done` purple; a set to come, its
/// numbers in `textTertiary`; the set it is on, while its bar is green, its name, "Set 2", in
/// `textPrimary`, its numbers being the large figures below. Resting, or through "Start in", no
/// bar is green and no label is a name. Every label reads its numbers in full where all of them
/// fit their bars, else every one reads reps alone; a name that doesn't fit its bar shows
/// nothing, the green bar alone marking the place (`SetLineLayout`). Name and numbers are both
/// laid out and swap by fading, never legible together.
struct SetLine: View {
    let progress: SetProgress
    let marks: [SetMark]
    let isOnSet: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.captionInPlace) private var captionInPlace

    var body: some View {
        // While the list crossfades, the labels as the screen has them now, in both copies, so
        // they change in place (`CaptionInPlace`); the bars crossfade with the list, as on the
        // caption line's rows.
        let marks = captionInPlace?.focus.sets ?? marks
        let labelsOnSet = captionInPlace?.isOnSet ?? isOnSet
        // The caption line's gap under the bars, so the figures stand where they do under it.
        VStack(alignment: .leading, spacing: Spacing.sm) {
            SetSegments(progress: progress, isOnSet: isOnSet)
            SetLineLayout(gap: Spacing.xs) {
                ForEach(Array(marks.enumerated()), id: \.offset) { _, mark in
                    let named = mark.state == .current && labelsOnSet
                    // With Reduce Motion, name and numbers change at once.
                    let numbersFade = reduceMotion ? nil : named ? Fade.out : Fade.inAfterOut
                    let nameFade = reduceMotion ? nil : named ? Fade.inAfterOut : Fade.out
                    numbers(mark.full, mark.state).fading(!named, on: numbersFade)
                    numbers(mark.short, mark.state).fading(!named, on: numbersFade)
                    candidate(Text(mark.name).font(.ppSetName).foregroundStyle(.pp(.textPrimary)))
                        .fading(named, on: nameFade)
                }
            }
        }
        .overlay { targets(marks) }
        .accessibilityHidden(true)
    }

    /// Where each set that opens takes a tap, its bar's column wide over its bar and label,
    /// published for `setTargets()`'s buttons, which stand outside the row's own element.
    private func targets(_ marks: [SetMark]) -> some View {
        HStack(spacing: Spacing.xs) {
            ForEach(Array(marks.enumerated()), id: \.offset) { index, mark in
                Color.clear
                    .frame(maxWidth: .infinity)
                    .setTarget(mark.opens ? .set(index) : nil, spoken: mark.spoken)
            }
        }
    }

    private func numbers(_ text: String, _ state: SetMark.State) -> some View {
        candidate(
            Text(AttributedString.monoNumbers(text, font: .ppCurrentProgress))
                .font(.ppCurrentProgress)
                .foregroundStyle(.pp(state == .logged ? .done : .textTertiary)),
        )
    }

    /// A way a label may read, at its own width where given room, cut to nothing where given
    /// none.
    private func candidate(_ text: some View) -> some View {
        text
            .lineLimit(1)
            .fixedSize()
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            .clipped()
    }
}

/// What a tap on the current exercise opens: a set of its line, by its index there, or one of
/// its large figures, by its index, for the set whose turn it is.
public enum SetTargets: Equatable, Sendable {
    case set(Int)
    case figure(Int)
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
                    ForEach(Array(spots.enumerated()), id: \.offset) { _, spot in
                        let rect = proxy[spot.bounds]
                        Button { openSet(spot.target) } label: {
                            Color.clear.contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .frame(width: rect.width, height: max(rect.height, Touch.minimum))
                        .position(x: rect.midX, y: rect.midY)
                        .accessibilityLabel(spot.spoken)
                        .accessibilityHint(spot.hint ?? "")
                    }
                }
            }
        }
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

/// Lays out a set line's labels, three subviews a set (its numbers in full, as reps alone, its
/// name), each set in its bar's column: `gap` apart, equal widths, as `SetSegments` draws
/// them. It measures every label's own width against the column: the full numbers where all
/// fit with room to spare before their neighbors (`labelGap`), else the reps alone; a name
/// where it fits. What it doesn't draw it gives no room, where
/// its clip leaves nothing. Decided in the pass that places them, from the text as laid out.
struct SetLineLayout: Layout {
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
        let count = subviews.count / 3
        guard count > 0 else { return }
        let column = max((bounds.width - gap * CGFloat(count - 1)) / CGFloat(count), 0)
        let shown = Self.shown(
            widths: subviews.map { $0.sizeThatFits(.unspecified).width },
            column: column,
            gap: gap,
        )
        let none = ProposedViewSize(width: 0, height: nil)
        let room = ProposedViewSize(width: column, height: nil)
        for set in 0 ..< count {
            let origin = CGPoint(x: bounds.minX + CGFloat(set) * (column + gap), y: bounds.minY)
            for part in 0 ..< 3 {
                let index = set * 3 + part
                subviews[index].place(at: origin, proposal: shown[index] ? room : none)
            }
        }
    }

    /// Which of the labels' readings get room, from their widths, three a set (full, reps
    /// alone, name), against a column's, columns `gap` apart: every set's full numbers where
    /// each leaves `labelGap` before the next column's start, else each one's reps alone where
    /// it fits; a name where it fits.
    static func shown(widths: [CGFloat], column: CGFloat, gap: CGFloat) -> [Bool] {
        let count = widths.count / 3
        let fits = { (index: Int) in widths[index] <= column }
        let full = (0 ..< count).allSatisfy { widths[$0 * 3] + labelGap <= column + gap }
        return (0 ..< count).flatMap { set in
            [full, !full && fits(set * 3 + 1), fits(set * 3 + 2)]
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
                name: "Set \(index + 1)",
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
