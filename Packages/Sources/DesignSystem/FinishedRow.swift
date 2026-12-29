import SwiftUI

/// A row of a finished workout's list (`FinishedList`): the workout screen's own, its name over
/// what was done, in purple. Open, it grows as the current exercise does, its name large, and in
/// place of the line under it, `content`.
///
/// Both of its shapes are laid out all along, one of them out of sight, so its height runs between
/// the two with the list, which moves with it, and how tall it will be is known before it opens
/// (`FinishedRowHeights`). The line has gone before the content comes in, and the plan's before
/// what was done.
public struct FinishedRow<Content: View>: View {
    private let name: String
    private let line: FinishedLine
    private let state: FinishedRowState
    private let content: Content

    public init(
        _ name: String,
        line: FinishedLine,
        state: FinishedRowState,
        @ViewBuilder content: () -> Content,
    ) {
        self.name = name
        self.line = line
        self.state = state
        self.content = content()
    }

    @Environment(\.restingLabelFloor) private var floor

    public var body: some View {
        let isOpen = state.isOpen
        FinishedRowLayout(open: isOpen ? 1 : 0, floor: floor) {
            GrowingName(
                title: name,
                growth: isOpen ? 1 : 0,
                color: isOpen || line.isDone && state.isDone ? .textPrimary : .textSecondary,
            )
            // The row in words, its line with it.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(line.spoken)
            .accessibilityAddTraits(isOpen ? .isHeader : line.isDone ? .isButton : [])
            .accessibilityAction { state.open() }
            .accessibilityIdentifier("finished.exercise")
            line.view(isDone: state.isDone)
                .modifier(Ramp(isOpen ? 1 : 0, from: 0.3, to: 0))
                .accessibilityHidden(true)
            content
                .modifier(Ramp(isOpen ? 1 : 0, from: 0.25, to: 0.75))
                .allowsHitTesting(isOpen)
                .accessibilityShown(isOpen)
            HeightProbe(shape: .closed)
            HeightProbe(shape: .open)
        }
        .modifier(SoftEnd(progress: isOpen ? 1 : 0))
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        .onTapGesture { state.open() }
        .accessibilityElement(children: .contain)
    }
}

/// What a closed row says under its name.
public struct FinishedLine {
    /// What the workout had there, shown until it becomes a finished one.
    var planned: String?
    /// "3 × 5 reps · 55 lb", or "Not done".
    var done: String
    var standing: PlanStanding
    var isDone: Bool
    /// At the trailing edge.
    var note: Note?
    var spoken: String

    /// What a row says at its end: next time's change, or how it moved since the last time.
    public struct Note: Equatable {
        public enum Tone {
            case next
            case up
            case quiet
        }

        let text: String
        let tone: Tone

        public init(_ text: String, _ tone: Tone) {
            self.text = text
            self.tone = tone
        }

        var color: ColorToken {
            switch tone {
            case .next: .textPrimary
            case .up: .accentThin
            case .quiet: .textSecondary
            }
        }
    }

    /// `spoken` is the whole row in words. `isDone` is false for one with nothing done, in gray.
    public init(
        planned: String? = nil,
        done: String,
        standing: PlanStanding = .same,
        isDone: Bool = true,
        note: Note? = nil,
        spoken: String,
    ) {
        self.planned = planned
        self.done = done
        self.standing = standing
        self.isDone = isDone
        self.note = note
        self.spoken = spoken
    }

    @MainActor
    fileprivate func view(isDone hasArrived: Bool) -> some View {
        ZStack(alignment: .topLeading) {
            if let planned {
                Self.text(planned, RowLabel.doneDetailInk)
                    .modifier(Ramp(hasArrived ? 1 : 0, from: 0.45, to: 0))
            }
            LineAndNote(line: self)
                .modifier(Ramp(hasArrived ? 1 : 0, from: 0.55, to: 1))
        }
    }

    @MainActor
    fileprivate static func text(_ text: String, _ color: ColorToken) -> some View {
        Text(AttributedString.monoNumbers(text, font: .ppRowDetailNumber))
            .font(.ppRowDetail)
            .foregroundStyle(.pp(color))
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// What was done, and its note at the trailing edge; under it at the accessibility sizes. One a tap
/// opens ends in a chevron saying so.
private struct LineAndNote: View {
    let line: FinishedLine
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xxs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.sm))
        HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
            layout {
                done.frame(maxWidth: .infinity, alignment: .leading)
                if let note = line.note {
                    FinishedLine.text(note.text, note.color)
                        .contentTransition(.opacity)
                        .layoutPriority(1)
                        .transition(.opacity)
                }
            }
            if line.isDone {
                Image(systemName: "chevron.down")
                    .font(.ppRowDetail.weight(.semibold))
                    .foregroundStyle(.pp(.rail))
            }
        }
        .animation(.fade, value: line.note)
    }

    private var done: some View {
        var text = AttributedString.monoNumbers(line.done, font: .ppRowDetailNumber)
        if line.isDone, line.standing != .same {
            var arrow = AttributedString("\u{00A0}" + line.standing.arrow)
            arrow.foregroundColor = .pp(line.standing.color)
            arrow.font = .ppRowDetail.weight(.semibold)
            text += arrow
        }
        return Text(text)
            .font(.ppRowDetail)
            .foregroundStyle(.pp(line.isDone ? .done : RowLabel.doneDetailInk))
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Opacity that runs from 0 to 1 over a part of a motion, `from` to `to` of its way: with `from`
/// past `to`, from 1 to 0. Read as the motion draws, so two parts of one never show together.
struct Ramp: ViewModifier, Animatable {
    var progress: CGFloat
    let from: CGFloat
    let to: CGFloat

    init(_ progress: CGFloat, from: CGFloat, to: CGFloat) {
        self.progress = progress
        self.from = from
        self.to = to
    }

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        content.opacity(min(max((progress - from) / (to - from), 0), 1))
    }
}

extension View {
    /// The last of an opening row's content, its large numbers: it comes in once the row has made
    /// room for all of it, so none is seen in part, and goes before the row closes over it.
    public func comesLast(inRow state: FinishedRowState) -> some View {
        modifier(Ramp(state.isOpen ? 1 : 0, from: 0.75, to: 1))
    }
}

/// Cuts a row off at its bottom as it opens and closes, over a fade rather than an edge, so what
/// the row uncovers comes out of the page and no number is sliced. At either end nothing is cut.
private struct SoftEnd: ViewModifier, Animatable {
    var progress: CGFloat

    private static let length: CGFloat = 56

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        content.mask {
            VStack(spacing: 0) {
                Rectangle()
                LinearGradient(
                    colors: [.black, .clear],
                    startPoint: .top,
                    endPoint: .bottom,
                )
                .frame(height: Self.length * min(4 * progress * (1 - progress), 1))
            }
            // The bottom alone.
            .padding([.top, .horizontal], -Spacing.xl)
        }
    }
}

/// How tall a row is closed and open, its insets in the rail with it.
struct FinishedRowHeights: Equatable {
    var closed: CGFloat = 0
    var open: CGFloat = 0

    struct Key: PreferenceKey {
        static let defaultValue: FinishedRowHeights? = nil

        static func reduce(value: inout FinishedRowHeights?, nextValue: () -> FinishedRowHeights?) {
            guard let next = nextValue() else { return }
            value = .init(
                closed: max(value?.closed ?? 0, next.closed),
                open: max(value?.open ?? 0, next.open),
            )
        }
    }
}

/// Nothing drawn, laid out as tall as the row would be in one of its shapes, which it reports.
private struct HeightProbe: View {
    enum Shape {
        case closed
        case open
    }

    let shape: Shape

    var body: some View {
        GeometryReader { proxy in
            let height = proxy.size.height + 2 * RailRowMetrics.verticalInset
            Color.clear.preference(
                key: FinishedRowHeights.Key.self,
                value: shape == .closed ? .init(closed: height) : .init(open: height),
            )
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A name over a line or an open row's content, both at the top, as tall as `open` has it between
/// the two; then a probe as tall as each. The node keeps to the name (`railNodeBaseline`).
private struct FinishedRowLayout: Layout {
    var open: CGFloat
    /// The least a closed row stands at.
    let floor: CGFloat

    var animatableData: CGFloat {
        get { open }
        set { open = newValue }
    }

    private static let lineGap = Spacing.xxs
    private static let contentGap = Spacing.sm

    private struct Heights {
        var name: CGFloat
        var closed: CGFloat
        var open: CGFloat
    }

    private func heights(_ width: CGFloat?, _ subviews: Subviews) -> Heights {
        let offer = ProposedViewSize(width: width, height: nil)
        let name = subviews[0].dimensions(in: offer)
        let line = subviews[1].sizeThatFits(offer).height
        let content = subviews[2].sizeThatFits(offer).height
        return Heights(
            name: name.height,
            closed: max(name[.closedNameHeight] + Self.lineGap + line, floor),
            open: max(name[.openNameHeight] + Self.contentGap + content, floor),
        )
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let heights = heights(proposal.width, subviews)
        return CGSize(
            width: proposal.width ?? 0,
            height: heights.closed + (heights.open - heights.closed) * open,
        )
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        let heights = heights(bounds.width, subviews)
        let offer = ProposedViewSize(width: bounds.width, height: nil)
        let under = bounds.minY + heights.name
        subviews[0].place(at: bounds.origin, proposal: offer)
        subviews[1].place(at: CGPoint(x: bounds.minX, y: under + Self.lineGap), proposal: offer)
        subviews[2].place(at: CGPoint(x: bounds.minX, y: under + Self.contentGap), proposal: offer)
        for (probe, height) in zip(subviews.suffix(2), [heights.closed, heights.open]) {
            probe.place(at: bounds.origin, proposal: ProposedViewSize(width: 0, height: height))
        }
    }

    func explicitAlignment(
        of guide: VerticalAlignment,
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) -> CGFloat? {
        guard guide == .firstTextBaseline || guide == .railNodeBaseline else { return nil }
        let offer = ProposedViewSize(width: bounds.width, height: nil)
        return bounds.minY + subviews[0].dimensions(in: offer)[guide]
    }
}

extension VerticalAlignment {
    private nonisolated enum ClosedNameHeight: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat {
            context.height
        }
    }

    private nonisolated enum OpenNameHeight: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat {
            context.height
        }
    }

    /// How tall a `GrowingName` is at each of its sizes, whichever it is at.
    nonisolated static let closedNameHeight = VerticalAlignment(ClosedNameHeight.self)
    nonisolated static let openNameHeight = VerticalAlignment(OpenNameHeight.self)
}
