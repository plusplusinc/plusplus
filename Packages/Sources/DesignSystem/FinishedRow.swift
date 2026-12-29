import SwiftUI

/// A row of a finished workout's list (`FinishedList`): the workout screen's own, its name over
/// what was done, in purple. A tap anywhere on it opens it.
///
/// It and the workout's row turn into each other: the plan's line has gone before what was done
/// comes in.
public struct FinishedRow: View {
    private let name: String
    private let line: FinishedLine
    private let isDone: Bool
    private let isFromFinish: Bool
    private let open: (() -> Void)?

    /// With no `open` it takes no tap. Until `isDone` it is the workout's row at rest, or, with
    /// `isFromFinish`, the quiet one of an exercise whose sets are all logged (`RowLabel`).
    public init(
        _ name: String,
        line: FinishedLine,
        isDone: Bool,
        isFromFinish: Bool = false,
        open: (() -> Void)?,
    ) {
        self.name = name
        self.line = line
        self.isDone = isDone
        self.isFromFinish = isFromFinish
        self.open = open
    }

    @Environment(\.restingLabelFloor) private var floor

    public var body: some View {
        Group {
            if let open {
                Button(action: open) { label }
                    .buttonStyle(.plain)
            } else {
                label
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(line.spoken)
        .accessibilityAddTraits(open == nil ? [] : .isButton)
        .accessibilityAction { open?() }
        .accessibilityIdentifier("finished.exercise")
    }

    private var label: some View {
        FinishedRowLayout(floor: floor) {
            GrowingName(
                title: name,
                growth: 0,
                color: !isDone && isFromFinish ? .textSecondary : .textPrimary,
            )
            line.view(
                hasArrived: isDone,
                plannedInk: isFromFinish ? RowLabel.doneDetailInk : .textSecondary,
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        // One log turning into another: its words change on the row, moving with it. Left to
        // itself a new line came in where the row was going, ahead of its name.
        .contentTransition(.opacity)
        .geometryGroup()
    }
}

/// What a finished exercise says under its name.
public struct FinishedLine {
    /// What the workout has there, shown while the row is the workout's.
    var planned: String?
    /// "3 × 5 reps  55 lb" (`SpacedParts`); nil in a row only the workout has.
    var done: String?
    var spoken: String

    /// `spoken` is the whole row in words.
    public init(planned: String? = nil, done: String?, spoken: String) {
        self.planned = planned
        self.done = done
        self.spoken = spoken
    }

    @MainActor
    fileprivate func view(hasArrived: Bool, plannedInk: ColorToken) -> some View {
        ZStack(alignment: .topLeading) {
            if let planned {
                Text(AttributedString.monoNumbers(planned, font: .ppRowDetailNumber))
                    .foregroundStyle(.pp(plannedInk))
                    .modifier(Ramp(hasArrived ? 1 : 0, from: 0.45, to: 0))
            }
            if let done {
                Text(AttributedString.monoNumbers(done, font: .ppRowDetailNumber))
                    .foregroundStyle(.pp(.done))
                    .modifier(Ramp(hasArrived ? 1 : 0, from: 0.55, to: 1))
            }
        }
        .font(.ppRowDetail)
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

/// A name over a line. The node keeps to the name (`railNodeBaseline`).
private struct FinishedRowLayout: Layout {
    /// The least the workout's row stands at.
    let floor: CGFloat

    private static let gap = Spacing.xxs

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let heights = heights(proposal.width, subviews)
        let stacked = heights.reduce(0, +) + Self.gap * CGFloat(max(heights.count - 1, 0))
        return CGSize(width: proposal.width ?? 0, height: max(stacked, floor))
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        let offer = ProposedViewSize(width: bounds.width, height: nil)
        var y = bounds.minY
        for (subview, height) in zip(subviews, heights(bounds.width, subviews)) {
            subview.place(at: CGPoint(x: bounds.minX, y: y), proposal: offer)
            y += height + Self.gap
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

    private func heights(_ width: CGFloat?, _ subviews: Subviews) -> [CGFloat] {
        subviews.map { $0.sizeThatFits(.init(width: width, height: nil)).height }
    }
}
