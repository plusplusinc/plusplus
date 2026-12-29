import SwiftUI

/// A row of a finished workout's list (`FinishedList`): the workout screen's own, its name over
/// what was done, in purple, and under that what next time asks for, or in Log how it moved since
/// the last time. A tap anywhere on it opens it.
///
/// It comes from the workout's row: the plan's line has gone before what was done comes in, and
/// the row grows for the line under it.
public struct FinishedRow: View {
    private let name: String
    private let line: FinishedLine
    private let isDone: Bool
    private let open: (() -> Void)?

    /// With no `open` it takes no tap.
    public init(
        _ name: String,
        line: FinishedLine,
        isDone: Bool,
        open: (() -> Void)?,
    ) {
        self.name = name
        self.line = line
        self.isDone = isDone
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
        FinishedRowLayout(arrived: isDone ? 1 : 0, floor: floor) {
            GrowingName(
                title: name,
                growth: 0,
                color: line.isDone && isDone ? .textPrimary : .textSecondary,
            )
            line.view(isDone: isDone)
            if let note = line.note {
                NoteLine(note: note)
                    .modifier(Ramp(isDone ? 1 : 0, from: 0.55, to: 1))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }
}

/// What a finished exercise says under its name.
public struct FinishedLine {
    /// What the workout had there, shown until it becomes a finished one.
    var planned: String?
    /// "Did 3 × 5 reps · 55 lb", or "Not done".
    var done: String
    var standing: PlanStanding
    var isDone: Bool
    var note: Note?
    var spoken: String

    /// The line under what was done.
    public enum Note: Equatable {
        /// What next time asks for, "3 × 5 reps · 60 lb", and whether that was changed.
        case next(String, isChanged: Bool)
        /// How it moved since the last time.
        case since(AttributedString)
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
                Text(AttributedString.monoNumbers(planned, font: .ppRowDetailNumber))
                    .foregroundStyle(.pp(RowLabel.doneDetailInk))
                    .modifier(Ramp(hasArrived ? 1 : 0, from: 0.45, to: 0))
            }
            Text(doneText)
                .foregroundStyle(.pp(isDone ? .done : RowLabel.doneDetailInk))
                .modifier(Ramp(hasArrived ? 1 : 0, from: 0.55, to: 1))
        }
        .font(.ppRowDetail)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var doneText: AttributedString {
        var text = AttributedString.monoNumbers(done, font: .ppRowDetailNumber)
        if isDone, standing != .same {
            var arrow = AttributedString("\u{00A0}" + standing.arrow)
            arrow.foregroundColor = .pp(standing.color)
            arrow.font = .ppRowDetail.weight(.semibold)
            text += arrow
        }
        return text
    }
}

/// A finished exercise's last line. Next time's ends in the chevrons the current exercise has by
/// what opens, and once changed is in the text's own color, its new numbers rolling in.
private struct NoteLine: View {
    let note: FinishedLine.Note
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            switch note {
            case let .next(text, isChanged):
                // In the words, so they follow the last of them onto another line.
                Text("""
                \(AttributedString.monoNumbers("Next time \(text)", font: .ppRowDetailNumber))\
                \u{00A0}\(chevrons)
                """)
                .foregroundStyle(.pp(isChanged ? .textPrimary : .textSecondary))
                .contentTransition(reduceMotion ? .opacity : .numericText())
            case let .since(text):
                Text(text).foregroundStyle(.pp(.textSecondary))
            }
        }
        .font(.ppRowDetail)
        .fixedSize(horizontal: false, vertical: true)
        .animation(reduceMotion ? .fade : .nudge, value: note)
    }

    private var chevrons: Text {
        Text(Image(systemName: "chevron.up.chevron.down"))
            .font(.ppCaption.weight(.semibold))
            .foregroundStyle(.pp(.rail))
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

/// A name over a line, and once `arrived`, another under it. The node keeps to the name
/// (`railNodeBaseline`).
private struct FinishedRowLayout: Layout {
    var arrived: CGFloat
    /// The least the workout's row stands at.
    let floor: CGFloat

    var animatableData: CGFloat {
        get { arrived }
        set { arrived = newValue }
    }

    private static let gap = Spacing.xxs

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let heights = heights(proposal.width, subviews)
        let before = max(stacked(heights.prefix(2)), floor)
        let after = max(stacked(heights[...]), floor)
        return CGSize(
            width: proposal.width ?? 0,
            height: before + (after - before) * arrived,
        )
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

    private func stacked(_ heights: ArraySlice<CGFloat>) -> CGFloat {
        heights.reduce(0, +) + Self.gap * CGFloat(max(heights.count - 1, 0))
    }
}
