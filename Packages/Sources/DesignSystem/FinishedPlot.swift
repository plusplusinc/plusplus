import SwiftUI

/// A `FinishedChart` as it is drawn: all of the workout, or the part of it zoomed to, with a finger
/// on it or not.
struct FinishedPlot: View {
    let trace: HeartRateTrace?
    let beats: FinishedChart.Beats?
    let sets: [[ClosedRange<Double>]]
    let part: FinishedChart.Part?
    let zoom: FinishedChart.Zoom
    let note: String?
    let follow: (Double?) -> Void
    let pick: (Double) -> Void

    /// Where a pinch left it, or a finger at an edge, until another exercise opens.
    private struct Held {
        let window: ChartWindow
        let opens: Int
    }

    /// Two fingers on it, from what was there as they came down.
    private struct Pinch {
        let window: ChartWindow
        let start: Double
    }

    @State private var width: CGFloat = 0
    /// How far across a finger on it is, from 0 to 1.
    @State private var finger: Double?
    @State private var held: Held?
    @State private var pinch: Pinch?
    @ScaledMetric(relativeTo: .caption) private var digit: CGFloat = 12
    /// How wide "100 high" is, and "100" over "high".
    @ScaledMetric(relativeTo: .caption) private var label: CGFloat = 52
    @ScaledMetric(relativeTo: .caption) private var stackedLabel: CGFloat = 26
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale

    init(
        trace: HeartRateTrace?,
        beats: FinishedChart.Beats?,
        sets: [[ClosedRange<Double>]],
        part: FinishedChart.Part?,
        zoom: FinishedChart.Zoom,
        note: String?,
        finger: Double?,
        follow: @escaping (Double?) -> Void,
        pick: @escaping (Double) -> Void,
    ) {
        self.trace = trace
        self.beats = beats
        self.sets = sets
        self.part = part
        self.zoom = zoom
        self.note = note
        self.follow = follow
        self.pick = pick
        _finger = State(initialValue: finger)
    }

    private static let side = FinishedDrawing.side

    /// All of the workout until an exercise is opened, then that one's part, but for a pinch since.
    private var window: ChartWindow {
        if let held, held.opens == zoom.opens {
            return held.window
        }
        return zoom.opens == 0 ? .whole : ChartWindow(zoom.window)
    }

    private var lineHeight: CGFloat {
        dynamicTypeSize.isAccessibilitySize ? FinishedChartMetrics.tallLine
            : FinishedChartMetrics.line
    }

    /// The axes' room at the sides, and half a label's over and under the line.
    private var insets: EdgeInsets {
        let axis = (dynamicTypeSize.isAccessibilitySize ? stackedLabel : label) + Spacing.sm
        return EdgeInsets(
            top: digit / 2 + Spacing.xxs,
            leading: axis,
            bottom: digit / 2 + Spacing.xxs,
            trailing: axis,
        )
    }

    var body: some View {
        let detail = trace.map { HeartRateDetail($0.runs, through: $0.peaks) }
        VStack(alignment: .leading, spacing: 0) {
            FinishedChartHeading(
                read: detail.flatMap(read(on:)),
                note: trace == nil ? note : nil,
                hasTrace: trace != nil,
            )
            .padding(.bottom, Spacing.xs)
            plot(detail)
            times
        }
    }

    /// What is under a finger.
    private func read(on detail: HeartRateDetail) -> FinishedChartHeading.Read? {
        guard let trace, let place = place(on: detail) else { return nil }
        return .init(
            name: part?.name ?? "",
            beats: trace.beats(at: place).formatted(.number.locale(locale)) + " bpm",
        )
    }

    /// Where on the line a finger is, across what is drawn.
    private func place(on detail: HeartRateDetail) -> CGPoint? {
        guard let finger else { return nil }
        let drawn = HeartRateTrace(
            runs: detail.drawn(in: window),
            lines: [],
            figures: [],
            spoken: "",
        )
        return drawn.place(at: finger).map { CGPoint(x: min(max($0.x, 0), 1), y: $0.y) }
    }

    private func plot(_ detail: HeartRateDetail?) -> some View {
        let insets = insets
        return ZStack(alignment: .topLeading) {
            if let trace, let detail {
                ZStack(alignment: .topLeading) {
                    if let beats {
                        let levels = beats.levels(on: trace)
                        FinishedChartLines(levels: levels, insets: insets)
                        FinishedChartAxis(
                            levels: levels,
                            edge: .trailing,
                            color: .textSecondary,
                            insets: insets,
                        )
                    }
                    FinishedDrawing(
                        trace: trace,
                        detail: detail,
                        sets: sets,
                        part: part,
                        window: window,
                        insets: insets,
                    )
                    // With Reduce Motion one goes where it is as the other comes.
                    .id(reduceMotion ? Shown(exercise: part?.exercise, opens: zoom.opens) : nil)
                    .transition(.opacity)
                    .animation(
                        reduceMotion ? .fade : .tapChange,
                        value: Shown(exercise: part?.exercise, opens: zoom.opens),
                    )
                }
                .transition(.opacity)
                // Outside any animation, so it is always right at the finger.
                if let place = place(on: detail) {
                    HeartRateDot(radius: FinishedChartMetrics.dot, color: .textPrimary)
                        .position(line.point(place, side: Self.side))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: lineHeight + insets.top + insets.bottom)
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
        .contentShape(.rect)
        .modifier(HeartRateTouch(
            leading: insets.leading,
            trailing: insets.trailing,
            side: Self.side,
            pick: { touch($0) },
            lift: lift,
            forget: {
                finger = nil
                follow(nil)
            },
            pinch: { change($0) },
        ))
        .background {
            if let edge {
                EdgePan { seconds in
                    hold(window.moved(by: edge * seconds))
                    finger.map(touch)
                }
            }
        }
    }

    private struct Shown: Hashable {
        let exercise: Int?
        let opens: Int
    }

    /// When what is drawn starts and ends, as the workout's clock had it, under the line's ends.
    private var times: some View {
        HStack(spacing: 0) {
            Text(zoom.time(max(window.lower, 0)))
            Spacer(minLength: Spacing.sm)
            Text(zoom.time(min(window.upper, 1)))
        }
        .font(.ppCaptionNumber)
        .foregroundStyle(.pp(.textSecondary))
        .lineLimit(1)
        .contentTransition(
            reduceMotion || pinch != nil || finger != nil ? .identity :
                .numericText(),
        )
        .padding(.leading, insets.leading)
        .padding(.trailing, insets.trailing)
        .opacity(trace == nil ? 0 : 1)
    }

    /// Where the line is drawn, from the plot's corner.
    private var line: CGRect {
        CGRect(
            x: 0,
            y: 0,
            width: width,
            height: lineHeight + insets.top + insets.bottom,
        )
        .inset(by: insets)
    }
}

/// Fingers on it.
extension FinishedPlot {
    private func hold(_ window: ChartWindow) {
        held = Held(window: window, opens: zoom.opens)
    }

    private func touch(_ share: Double) {
        guard trace != nil else { return }
        let share = min(max(share, 0), 1)
        finger = share
        follow(window.place(across: share))
    }

    /// Lifted, it opens the exercise there; on the one already open, with all of the workout drawn,
    /// it zooms to that as opening it would.
    private func lift() {
        guard let finger else { return }
        self.finger = nil
        let isOpen = part?.exercise == zoom.exercise
        pick(window.place(across: finger))
        if isOpen, window == .whole {
            withAnimation(reduceMotion ? .fade : .tapChange) { hold(ChartWindow(zoom.window)) }
        }
    }

    private func change(_ change: HeartRatePinch) {
        guard trace != nil else { return }
        switch change {
        case let .moved(share, scale):
            let pinch = pinch ?? Pinch(window: window, start: share)
            self.pinch = pinch
            hold(pinch.window.pinched(
                by: scale,
                across: share,
                from: pinch.start,
                least: zoom.least,
            ))
        case .ended:
            pinch = nil
            withAnimation(reduceMotion ? .fade : .tapChange) {
                hold(window.settled(least: zoom.least))
            }
        }
    }

    /// How fast what is drawn moves under a finger held at one of its ends, in its own width a
    /// second; nil with nothing more that way.
    private var edge: Double? {
        guard let finger else { return nil }
        let reach = FinishedChartMetrics.edge
        if finger < reach, window.lower > 0 {
            return -FinishedChartMetrics.edgeSpeed * (1 - finger / reach)
        }
        if finger > 1 - reach, window.upper < 1 {
            return FinishedChartMetrics.edgeSpeed * (1 - (1 - finger) / reach)
        }
        return nil
    }
}

/// While it is there, says how many seconds each frame took.
private struct EdgePan: View {
    let step: (TimeInterval) -> Void

    var body: some View {
        TimelineView(.animation) { timeline in
            Color.clear
                .onChange(of: timeline.date) { last, now in
                    // Late by more than that, it goes on from where it was.
                    step(min(now.timeIntervalSince(last), 0.05))
                }
        }
    }
}
