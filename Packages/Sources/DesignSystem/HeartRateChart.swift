import SwiftUI

/// A finished workout's heart rate, from its start, leading, to its end, trailing: one line over
/// faint lines at round heart rates with their numbers (`HeartRateGrid`), under "Heart rate" and
/// its lowest, average, and highest. Its size, scale, and words never change.
///
/// What changes is how much of the line is lit, in the text's color, the rest of it at half
/// strength (`HeartRateLitShape`): the stretches of the exercises on the screen, their edges
/// moving with the scroll (`HeartRateLight`); or, with an exercise `open`, that one's, with a
/// purple dot where each of its sets was logged. A superset's exercises, done by turns, each have
/// several stretches. Opening, shutting, and switching go in the row's own motion (`unfold`); with
/// Reduce Motion they crossfade.
///
/// A touch on a stretch opens its exercise as it lifts. A finger along the line lights the stretch
/// under it, with a tick from one to the next; a move more up or down than across is the scroll
/// view's. A workout of one exercise is lit whole and does nothing.
///
/// It draws itself once, from the start to the end; with Reduce Motion it is there already.
/// VoiceOver reads it as one element and steps through its sets with a swipe up or down.
public struct HeartRateChart: View {
    private let trace: HeartRateTrace
    private let path: HeartRatePath
    private let open: String?
    private let light: HeartRateLight
    private let onOpen: (String) -> Void

    /// The exercise whose stretch a finger is on.
    @State private var touched: String?
    /// The set VoiceOver has stepped to.
    @State private var stepped: HeartRateTrace.Mark.ID?
    @State private var isDrawn = false
    private var room = HeartRateRoom()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        _ trace: HeartRateTrace,
        open: String? = nil,
        touched: String? = nil,
        light: HeartRateLight = HeartRateLight(),
        onOpen: @escaping (String) -> Void = { _ in },
    ) {
        self.trace = trace
        path = HeartRatePath(trace.exercises)
        self.open = trace.exercises.count > 1 ? open : nil
        self.light = light
        self.onOpen = onOpen
        _touched = State(initialValue: touched)
    }

    /// How long it takes to draw: unhurried, as nothing waits on it.
    private static let drawing = 0.9

    public var body: some View {
        let isTouchable = trace.exercises.count > 1
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HeartRateHeading(figures: trace.figures)
            plot
                .contentShape(.rect)
                .modifier(HeartRateTouch(
                    trailing: room.insets.trailing,
                    pick: { touched = path.exercise(at: $0) },
                    lift: {
                        if let touched {
                            onOpen(touched)
                        }
                        touched = nil
                    },
                    forget: { touched = nil },
                ))
                .allowsHitTesting(isTouchable)
        }
        .sensoryFeedback(.picked, trigger: touched) { $1 != nil }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(trace.spoken)
        .accessibilityValue(
            trace.marks.first { $0.id == stepped }?.spoken ?? trace.marks.spokenCount,
        )
        .accessibilityHint(trace.marks.isEmpty ? "" : "Swipe up or down to go through the sets.")
        .accessibilityAdjustableAction { direction in
            let last = trace.marks.first { $0.id == stepped }
            if let mark = trace.marks.step(direction, from: last) {
                stepped = mark.id
            }
        }
    }

    private var plot: some View {
        ZStack {
            HeartRateShape(runs: trace.runs)
                .stroke(.pp(.textPrimary), style: HeartRatePlot.stroke(HeartRateMetrics.line))
                .padding(room.insets)
                .mask {
                    HeartRateMask(path: path, light: light, picked: touched ?? open)
                        .padding(room.insets)
                }
            dots
        }
        .mask(alignment: .leading) {
            // Past the edges, so no round end is cut.
            Rectangle()
                .padding(-Spacing.sm)
                .scaleEffect(x: isDrawn || reduceMotion ? 1 : 0, anchor: .leading)
                .animation(Animation.easeInOut(duration: Self.drawing), value: isDrawn)
        }
        .background {
            HeartRateGrid(lines: trace.lines, insets: room.insets, digit: room.digit)
        }
        .frame(height: HeartRateMetrics.height + room.insets.top + room.insets.bottom)
        .onAppear { isDrawn = true }
    }

    /// Each always here, so only its fade moves.
    private var dots: some View {
        GeometryReader { proxy in
            let plot = CGRect(origin: .zero, size: proxy.size).inset(by: room.insets)
            let drawn = HeartRateDrawn(trace, width: plot.width)
            ForEach(trace.marks) { mark in
                let isShown = mark.exercise == open && touched ?? open == open
                HeartRateDot(radius: HeartRateMetrics.dot(of: trace.marks.count))
                    .animation(.fade) { $0.opacity(isShown ? 1 : 0) }
                    .position(plot.point(drawn.dots[mark.id] ?? mark.place))
            }
        }
    }
}

/// The one part of the page a scroll redraws: the lit part of the line whole, and the rest of it
/// at half strength.
private struct HeartRateMask: View {
    let path: HeartRatePath
    let light: HeartRateLight
    let picked: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    private var rest: Double {
        contrast == .increased ? 0.65 : 0.45
    }

    var body: some View {
        ZStack {
            Rectangle()
                .padding(-Spacing.sm)
                .opacity(rest)
            HeartRateLitShape(path, rows: light.rows, picked: picked)
                .id(reduceMotion ? picked : nil)
                .transition(.opacity)
        }
        .animation(reduceMotion ? .fade : .unfold, value: picked)
    }
}

/// The room around a chart's line, for the numbers trailing and what stands on its top and bottom.
struct HeartRateRoom: DynamicProperty {
    /// How wide three digits are, and how high one is with a little room.
    @ScaledMetric(relativeTo: .caption) private var digits: CGFloat = 24
    @ScaledMetric(relativeTo: .caption) var digit: CGFloat = 12

    var insets: EdgeInsets {
        let room = max(Spacing.sm, digit / 2)
        return EdgeInsets(top: room, leading: 0, bottom: room, trailing: digits + Spacing.sm)
    }
}

/// The chart's measures, in points: fixed, as a picture's are, whatever the text size.
nonisolated enum HeartRateMetrics {
    /// A finished workout's line's height; with the room around it, 104 at the usual text size.
    static let height: CGFloat = 88
    /// About a running workout's: the lowest a line is drawn (`HeartRateDrawn`).
    static let lowest: CGFloat = 56

    static let line: CGFloat = 2
    static let ring: CGFloat = 2
    /// A running workout's newest reading's dot's radius.
    static let newest: CGFloat = 4

    /// A dot's radius, smaller where there are many.
    static func dot(of count: Int) -> CGFloat {
        count > 12 ? 3.5 : 4.5
    }
}

#Preview {
    let runs = [(0 ..< 90).map { index -> CGPoint in
        let place = Double(index)
        return CGPoint(x: place / 89, y: 0.5 + 0.5 * sin(place / 3))
    }]
    let trace = HeartRateTrace(
        runs: runs,
        lines: [.init("100", at: 0.1), .init("130", at: 0.5), .init("160", at: 0.95)],
        figures: ["low 96", "avg 132", "high 161"],
        marks: (0 ..< 6).map {
            .init(
                id: $0,
                exercise: $0 < 3 ? "a" : "b",
                name: $0 < 3 ? "Pull-up" : "Plank",
                detail: "Set \($0 % 3 + 1) of 3 · 148 bpm",
                spoken: "Pull-up",
                at: runs[0][10 + $0 * 13],
            )
        },
        exercises: [
            .init(id: "a", stretches: [0 ... 0.4]),
            .init(id: "b", stretches: [0.4 ... 1]),
        ],
        spoken: "Heart rate",
    )
    VStack(spacing: Spacing.xl) {
        HeartRateChart(trace)
        HeartRateChart(trace, open: "a")
    }
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
