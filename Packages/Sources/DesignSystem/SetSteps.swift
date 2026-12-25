import SwiftUI

/// Whether a `ValueRow`'s value is one number for every set or each set's own, and, for each set,
/// its line: its name, then its number between its own − and + keys. The choice sits over the
/// row's keys, which the lines take the place of (`SetStepLines`).
public struct SetSteps {
    public struct Line: Identifiable {
        /// The set's round, from 1.
        public let id: Int
        let name: String
        /// Its name as VoiceOver reads it, "Monday" for "Mon".
        let spokenName: String
        let value: String
        let number: Double
        let spokenValue: String
        let canDecrease: Bool
        let canIncrease: Bool
        let ruler: ValueRuler?

        public init(
            id: Int,
            name: String,
            spokenName: String? = nil,
            value: String,
            number: Double,
            spokenValue: String,
            canDecrease: Bool,
            canIncrease: Bool,
            ruler: ValueRuler? = nil,
        ) {
            self.id = id
            self.name = name
            self.spokenName = spokenName ?? name
            self.value = value
            self.number = number
            self.spokenValue = spokenValue
            self.canDecrease = canDecrease
            self.canIncrease = canIncrease
            self.ruler = ruler
        }

        /// Whether it reads and steps as `other` does, their rulers aside.
        func showsSame(as other: Self) -> Bool {
            id == other.id && name == other.name && value == other.value
                && number == other.number && spokenValue == other.spokenValue
                && canDecrease == other.canDecrease && canIncrease == other.canIncrease
        }
    }

    let label: String
    /// Whether the numbers are times, "18m 20s", which take more room between the keys.
    let isTime: Bool
    let isVariable: Binding<Bool>
    let lines: [Line]
    let onStep: (Line.ID, StepKey) -> Void

    /// How far a word or a number narrows to fit its place, before it is cut.
    static let shrink = 0.7

    /// `lines` hold each set's own number while `isVariable`, else every one the shared number.
    public init(
        label: String,
        isTime: Bool = false,
        isVariable: Binding<Bool>,
        lines: [Line],
        onStep: @escaping (Line.ID, StepKey) -> Void,
    ) {
        self.label = label
        self.isTime = isTime
        self.isVariable = isVariable
        self.lines = lines
        self.onStep = onStep
    }

    var choice: some View {
        SegmentedChoice(
            label: label,
            choices: [(false, "Constant"), (true, "Variable")],
            selection: isVariable,
        )
    }

    /// The sets' numbers added up, by which the row's digits roll up or down as one set's change;
    /// nil while they are one number.
    var total: Double? {
        isVariable.wrappedValue ? lines.reduce(0) { $0 + $1.number } : nil
    }
}

/// Whether the keys were just tapped: for `length` after a step, a tap where the key was still
/// steps. A step on a line below the ruler's brings the ruler to it at once, which moves the line
/// up, out from under the finger, and leaves its own ruler there.
enum StepRun {
    static let length = Duration.seconds(1)

    /// Whether one begun by the step at `last` still runs at `now`.
    static func isRunning(since last: ContinuousClock.Instant?, at now: ContinuousClock.Instant)
        -> Bool
    {
        last.map { $0.duration(to: now) < length } ?? false
    }
}

/// The lines of a `SetSteps`, one under another. One is picked, the first to begin with, on a
/// lighter card, with its ruler under it where the value has one; a tap anywhere on another moves
/// the card and the ruler there, so the lines keep one height. Constant is that one line alone,
/// off its card, its keys grown over its name and its number: between the two the keys and the
/// ruler are the same views, and the other lines open around them. With Reduce Motion the lines
/// take their places at once and the ones coming and going fade.
struct SetStepLines: View {
    let steps: SetSteps
    /// Whether its row is open; a ruler is built only while it is.
    let isOpen: Bool

    /// The line on the card, whose ruler shows.
    @State private var picked: SetSteps.Line.ID
    @State private var lastStep: ContinuousClock.Instant?
    @State private var rulerWidth: CGFloat = 0
    @State private var isRulerMoving = false
    @State private var rulerBuild = 0
    @State private var rulerSteps = RulerSteps()
    @Namespace private var cards

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// A number's room between its keys.
    @ScaledMetric(relativeTo: .body) private var valueWidth: CGFloat = 72
    /// The same for a time: "18m 20s" with a clear gap on either side.
    @ScaledMetric(relativeTo: .body) private var timeWidth: CGFloat = 104
    /// A name's room before the keys, "Set 3", which they narrow to leave.
    @ScaledMetric(relativeTo: .body) private var nameWidth: CGFloat = 64

    static let keyHeight: CGFloat = 48
    /// The keys' inset in the card, and what it takes off their corners, so the two are
    /// concentric.
    static let cardInset = Spacing.xs

    /// `picked` is the line it opens on.
    init(
        steps: SetSteps,
        isOpen: Bool,
        picked: SetSteps.Line.ID = 1,
    ) {
        self.steps = steps
        self.isOpen = isOpen
        _picked = State(initialValue: picked)
    }

    /// Where a line's ruler goes, apart from the line itself.
    private struct RulerPlace: Hashable {
        let line: SetSteps.Line.ID
    }

    /// Whose number the ruler sets: a line's own, or the one they share.
    private struct RulerOwner: Hashable {
        let line: SetSteps.Line.ID
        let isVariable: Bool
    }

    private var isVariable: Bool {
        steps.isVariable.wrappedValue
    }

    /// The picked line's place, or the last one's once its set is taken away.
    private var shownID: SetSteps.Line.ID {
        min(picked, steps.lines.last?.id ?? picked)
    }

    private var shownLine: SetSteps.Line? {
        steps.lines.first { $0.id == shownID }
    }

    private var columns: StepLineLayout.Columns {
        .init(
            valueWidth: steps.isTime ? timeWidth : valueWidth,
            nameWidth: nameWidth,
            isStacked: dynamicTypeSize.isAccessibilitySize,
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(steps.lines.filter { isVariable || $0.id == shownID }) { line in
                lineAndRoom(line)
                    .matchedGeometryEffect(id: line.id, in: cards)
                    .transition(.asymmetric(
                        insertion: .opacity.animation(.fade.delay(Motion.keyStrike)),
                        removal: .opacity.animation(.quickChange),
                    ))
            }
        }
        // One ruler and one card, which go from line to line together, under them all: passing a
        // line, they go behind its keys.
        .background {
            if let ruler = shownLine?.ruler {
                drawn(ruler)
            }
        }
        .background {
            RoundedRectangle(cornerRadius: Radius.key)
                .fill(.pp(.pill))
                .matchedGeometryEffect(id: shownID, in: cards, isSource: false)
                .opacity(isVariable ? 1 : 0)
        }
        // A flick still running belongs to the number it began on: the ruler starts afresh on
        // another, rather than run on over it.
        .onChange(of: RulerOwner(line: shownID, isVariable: isVariable)) {
            guard isRulerMoving else { return }
            isRulerMoving = false
            rulerBuild += 1
        }
    }

    /// A line, and under the picked one its ruler's room: the ruler itself is drawn under the
    /// lines, one for them all.
    private func lineAndRoom(_ line: SetSteps.Line) -> some View {
        let isPicked = line.id == shownID
        return VStack(spacing: 0) {
            StepLine(
                line: line,
                isVariable: isVariable,
                isPicked: isPicked,
                columns: columns,
                onPick: { pick(line) },
                onStep: { step($0, line) },
            )
            .equatable()
            // Each line keeps the card's room around its keys whether or not the card is there,
            // so none moves as it comes.
            .padding(isVariable ? Self.cardInset : 0)
            // Anywhere on the line but its keys, which pick it as they step it.
            .contentShape(.rect)
            .onTapGesture { pick(line) }
            if isPicked, let ruler = line.ruler {
                ruler.shown(false)
                    .matchedGeometryEffect(id: RulerPlace(line: line.id), in: cards)
                    .padding(.horizontal, -ValueRowFill.controlInset)
                    .padding(.top, isVariable ? Spacing.sm : Spacing.md)
                    .padding(.bottom, Spacing.sm)
            }
        }
    }

    private func drawn(_ ruler: ValueRuler) -> some View {
        ruler.shown(isOpen)
            .steps(rulerSteps)
            .alsoOnMotionChange { isRulerMoving = $0 != .resting }
            .id(rulerBuild)
            .transition(.identity)
            // Kept within the card's sides, and faded out toward them as it is toward the fill's
            // own.
            .mask {
                HStack(spacing: 0) {
                    edge(from: .leading, to: .trailing)
                    Color.black
                    edge(from: .trailing, to: .leading)
                }
                .padding(.horizontal, isVariable ? ValueRowFill.controlInset : 0)
            }
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { rulerWidth = $0 }
            // Its room above and below too, so no tap between it and the line is lost.
            .padding(.vertical, Spacing.sm)
            .contentShape(.rect)
            .simultaneousGesture(SpatialTapGesture().onEnded { stepOn(at: $0.location.x) })
            .padding(.vertical, -Spacing.sm)
            .matchedGeometryEffect(id: RulerPlace(line: shownID), in: cards, isSource: false)
    }

    /// One side of the ruler's fade toward the card's.
    private func edge(from outer: UnitPoint, to inner: UnitPoint) -> some View {
        LinearGradient(
            colors: [isVariable ? .clear : .black, .black],
            startPoint: outer,
            endPoint: inner,
        )
        .frame(width: Spacing.md)
    }

    private func pick(_ line: SetSteps.Line) {
        guard isVariable else { return }
        withAnimation(reduceMotion ? nil : .tapChange) {
            picked = line.id
        }
    }

    private func step(_ key: StepKey, _ line: SetSteps.Line) {
        guard key == .increase ? line.canIncrease : line.canDecrease else { return }
        pick(line)
        lastStep = .now
        rulerSteps.count += 1
        withAnimation(.quickChange) {
            steps.onStep(line.id, key)
        }
    }

    /// A tap on the ruler, right after a step, in the column of one of its line's keys.
    private func stepOn(at x: CGFloat) {
        let inset = ValueRowFill.controlInset + Self.cardInset
        guard isVariable, StepRun.isRunning(since: lastStep, at: .now), let line = shownLine,
              let key = columns.key(at: x - inset, width: rulerWidth - inset * 2)
        else { return }
        step(key, line)
    }
}

#Preview {
    @Previewable @State var isVariable = true
    @Previewable @State var reps = [12, 10, 8]
    SetStepLines(
        steps: SetSteps(
            label: "Reps",
            isVariable: $isVariable.animation(.roll),
            lines: reps.enumerated().map { index, reps in
                .init(
                    id: index + 1,
                    name: "Set \(index + 1)",
                    value: "\(reps)",
                    number: Double(reps),
                    spokenValue: "\(reps) reps",
                    canDecrease: true,
                    canIncrease: true,
                )
            },
            onStep: { set, key in reps[set - 1] += key == .increase ? 1 : -1 },
        ),
        isOpen: true,
    )
    .padding(Spacing.sm)
    .valueRowFill()
    .padding()
    .background(Color.pp(.background))
}
