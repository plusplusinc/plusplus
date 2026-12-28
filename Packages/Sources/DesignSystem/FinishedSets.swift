import SwiftUI

/// What was done of a finished workout's open exercise: its sets as the current exercise's are
/// drawn, those done opening on a tap (`openSet`), an arrow where one went over or under its plan,
/// and any left undone a gray bar. A set with one side alone done (`halves`) has half its bar
/// purple. At the
/// accessibility sizes they are listed under their bars, one to a line.
public struct FinishedSets: View {
    private let marks: [SetMark]
    private let isPerSide: Bool
    private let halves: Set<Int>

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(_ marks: [SetMark], isPerSide: Bool, halves: Set<Int> = []) {
        self.marks = marks
        self.isPerSide = isPerSide
        self.halves = halves
    }

    public var body: some View {
        let done = marks.indices.filter { marks[$0].state == .logged }
        let progress = SetProgress(
            done: done.count,
            total: marks.count,
            sidesDone: isPerSide ? 0 : nil,
            doneSets: Set(done).subtracting(halves),
            halfSets: halves,
            spoken: "",
        )
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    SetSegments(progress: progress, isOnSet: false)
                    LoggedSets(marks: marks)
                }
            } else {
                SetLine(progress: progress, marks: marks, isOnSet: false)
            }
        }
        .setTargets()
    }
}

/// "Next time" over the numbers it asks for, as "Start in" is over its count, with a pill that has
/// them all take what was done, or once they have, puts them back. The heading keeps the pill's
/// height without one.
public struct NextTimeHeading: View {
    /// What the pill does.
    public enum Offer: Equatable {
        case useDone
        case undo

        var title: String {
            switch self {
            case .useDone: "Use what you did"
            case .undo: "Undo"
            }
        }
    }

    private let offer: Offer?
    private let action: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(_ offer: Offer?, action: @escaping () -> Void) {
        self.offer = offer
        self.action = action
    }

    public var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(HStackLayout(spacing: Spacing.sm))
        layout {
            Text("Next time")
                .font(.ppFigureCaption)
                .foregroundStyle(.pp(.textSecondary))
                .fixedSize()
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            if let offer {
                Button(offer.title, action: action)
                    .buttonStyle(SmallPillStyle())
                    // Whole, wrapping at the largest text sizes rather than cut short.
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 1 : 0.7)
                    .multilineTextAlignment(.leading)
                    .layoutPriority(1)
                    .id(offer)
                    .transition(.opacity)
            }
        }
        .frame(minHeight: Touch.minimum)
        // Taller than a touch, the pill keeps clear of the numbers.
        .padding(.bottom, dynamicTypeSize.isAccessibilitySize ? Spacing.md : 0)
        .animation(.fade, value: offer)
    }
}

/// A gray capsule beside a heading, slimmer than `.pill` and taking touches as tall as one.
private struct SmallPillStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.ppRowDetail.weight(.semibold))
            .foregroundStyle(.pp(.textPrimary))
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.sm)
            .background(.pp(.pill), in: .capsule)
            .frame(minHeight: Touch.minimum)
            .contentShape(.rect)
            .keyPress(isPressed: configuration.isPressed)
    }
}

/// One of the numbers next time asks for, large.
public struct StepFigure: Equatable, Identifiable {
    public let id: Int
    let number: String
    /// "lb".
    let unit: String
    /// "was 45", where it was changed.
    let was: String?
    let spoken: String
    let canGoUp: Bool
    let canGoDown: Bool

    public init(
        id: Int,
        number: String,
        unit: String,
        was: String?,
        spoken: String,
        canGoUp: Bool,
        canGoDown: Bool,
    ) {
        self.id = id
        self.number = number
        self.unit = unit
        self.was = was
        self.spoken = spoken
        self.canGoUp = canGoUp
        self.canGoDown = canGoDown
    }

    var caption: String {
        was.map { "\(unit), \($0)" } ?? unit
    }
}

/// The current exercise's large figures, side by side, set by the chevrons beside each: a tap
/// steps it, and a hold keeps going. A tap on a figure opens its exact values. All are one size,
/// the largest that fits the longest, "6–10" or "102.5", beside its chevrons. At the
/// accessibility sizes they stand one over the other.
///
/// VoiceOver steps each with a swipe up or down.
public struct StepFigures: View {
    private let figures: [StepFigure]
    private let step: (Int, Bool) -> Void
    private let open: (Int) -> Void

    @State private var widest: CGFloat = 0
    @State private var column: CGFloat = 0
    @State private var steps = 0
    @ScaledMetric(relativeTo: CurrentFigure.textStyle) private var size = CurrentFigure.size
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `step` gets a figure's id and whether it goes up.
    public init(
        _ figures: [StepFigure],
        step: @escaping (Int, Bool) -> Void,
        open: @escaping (Int) -> Void,
    ) {
        self.figures = figures
        self.step = step
        self.open = open
    }

    private static let chevrons = Touch.minimum
    /// How tall SF Mono's digits are, of its size.
    private static let digits: CGFloat = 0.705

    /// The figures' size, all of them the one that fits the longest.
    private var fitted: CGFloat {
        let room = column - Self.chevrons
        guard widest > 0, column > 0, widest > room else { return size }
        return size * max(room, 0) / widest
    }

    public var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.lg))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Spacing.md))
        layout {
            ForEach(figures) { figure in
                view(figure)
                    // Its share whatever the number's width, before that is fitted to it, so the
                    // row's height is right from the first.
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                    .onGeometryChange(for: CGFloat.self, of: \.size.width) { column = $0 }
            }
            // One figure keeps to its half, as the current exercise's does.
            if figures.count == 1, !dynamicTypeSize.isAccessibilitySize {
                Color.clear.frame(maxWidth: .infinity, maxHeight: 0)
            }
        }
        .background(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                ForEach(figures) { figure in
                    Text(figure.number)
                        .font(.system(size: size, weight: .bold, design: .monospaced))
                        .fixedSize()
                }
            }
            .hidden()
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { widest = $0 }
        }
        .sensoryFeedback(.picked, trigger: steps)
    }

    private func view(_ figure: StepFigure) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Button { open(figure.id) } label: {
                    Text(figure.number)
                        .font(.system(size: fitted, weight: .bold, design: .monospaced))
                        .foregroundStyle(.pp(.textPrimary))
                        .lineLimit(1)
                        .fixedSize()
                        .contentTransition(reduceMotion ? .opacity : .numericText())
                        .figureBox(size: fitted)
                        // As tall as a full-size one's digits, so a longer number moves nothing,
                        // and as far over its caption.
                        .frame(height: size * Self.digits)
                        // Taller than its chevrons, it keeps its own room.
                        .padding(.vertical, dynamicTypeSize.isAccessibilitySize ? Spacing.sm : 0)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                VStack(spacing: 0) {
                    chevron("chevron.up", figure, isUp: true, isOn: figure.canGoUp)
                    chevron("chevron.down", figure, isUp: false, isOn: figure.canGoDown)
                }
                .padding(.vertical, -Spacing.sm)
            }
            Text(AttributedString.monoNumbers(figure.caption, font: .ppRowDetailNumber))
                .font(.ppFigureCaption)
                .foregroundStyle(.pp(.textSecondary))
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
                // As near a smaller number as a full-size one.
                .offset(y: (fitted - size) * Self.digits / 2)
        }
        .animation(reduceMotion ? .fade : .nudge, value: figure)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Next time")
        .accessibilityValue(figure.spoken)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Opens its values.")
        .accessibilityAction { open(figure.id) }
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: go(figure, isUp: true)
            case .decrement: go(figure, isUp: false)
            @unknown default: break
            }
        }
        .accessibilityIdentifier("next.figure.\(figure.id)")
    }

    private func chevron(
        _ symbol: String,
        _ figure: StepFigure,
        isUp: Bool,
        isOn: Bool,
    ) -> some View {
        Button { go(figure, isUp: isUp) } label: {
            Image(systemName: symbol)
                .font(.system(.title2, weight: .semibold))
                .foregroundStyle(.pp(isOn ? .textPrimary : .rail))
                // A pair by its number, as the current exercise's, each with a touch's room, and
                // closer beside a smaller number, so the lower keeps off the caption.
                .padding(.leading, Spacing.sm)
                .padding(isUp ? .bottom : .top, Spacing.sm * fitted / size)
                .frame(
                    width: Self.chevrons,
                    height: Touch.minimum,
                    alignment: isUp ? .bottomLeading : .topLeading,
                )
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .disabled(!isOn)
    }

    private func go(_ figure: StepFigure, isUp: Bool) {
        guard isUp ? figure.canGoUp : figure.canGoDown else { return }
        steps += 1
        step(figure.id, isUp)
    }
}

/// What a finished workout's title says under its name, when it was and how long it took: the
/// day in a purple pill, where the workout screen has its own, and "42 min" beside it. It opens
/// nothing, and VoiceOver reads it as text.
public struct FinishedDay: View {
    private let day: String
    private let length: String
    private let spoken: String

    public init(day: String, length: String, spoken: String) {
        self.day = day
        self.length = length
        self.spoken = spoken
    }

    public var body: some View {
        HStack(spacing: Spacing.sm) {
            Text(day)
                .fontWeight(.semibold)
                .foregroundStyle(.pp(.background))
                .padding(.horizontal, Spacing.md - Spacing.xs)
                .padding(.vertical, Spacing.xs + Spacing.xxs)
                .background(.pp(.done), in: .capsule)
            Text(AttributedString.monoNumbers(length, font: .ppRowDetailNumber))
                .foregroundStyle(.pp(.textSecondary))
        }
        .font(.ppRowDetail)
        .lineLimit(1)
        .minimumScaleFactor(0.55)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }
}

#Preview {
    VStack(alignment: .leading, spacing: Spacing.lg) {
        FinishedDay(day: "Thu, Dec 24", length: "42 min", spoken: "")
        FinishedSets(
            [
                SetMark(full: "5×55", short: "5", state: .logged, opens: true),
                SetMark(full: "4×55", short: "4", state: .logged, opens: true, standing: .less),
            ],
            isPerSide: false,
        )
        NextTimeHeading(.useDone) { }
        StepFigures(
            [
                .init(
                    id: 0,
                    number: "6–10",
                    unit: "reps",
                    was: "was 8",
                    spoken: "",
                    canGoUp: true,
                    canGoDown: true,
                ),
                .init(
                    id: 1,
                    number: "55",
                    unit: "lb",
                    was: nil,
                    spoken: "",
                    canGoUp: true,
                    canGoDown: false,
                ),
            ],
            step: { _, _ in },
            open: { _ in },
        )
    }
    .padding()
    .background(Color.pp(.background))
}
