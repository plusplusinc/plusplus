import SwiftUI

/// A finished workout's heart rate, under the bar: one line from its start to its end over faint
/// lines at round heart rates, each set done a purple stretch of it, as long as the set lasted.
/// Behind the part that was the open exercise's, a gray band, more than one where it was gone
/// back to, with the highest it got there over the line. The bands glide from one exercise to the
/// next; the line never changes.
///
/// A finger on it reads it, a dot and the heart rate there, and opens the exercise whose time it
/// is, `pick` told each place it is at, from 0 to 1. VoiceOver reads it all as one element.
public struct FinishedChart: View {
    /// The open exercise's part.
    public struct Part: Equatable, Sendable {
        let bands: [ClosedRange<Double>]
        let highest: CGPoint?
        let beats: String

        /// `highest` is where on the line `beats` is, "151".
        public init(bands: [ClosedRange<Double>], highest: CGPoint?, beats: String) {
            self.bands = bands
            self.highest = highest
            self.beats = beats
        }
    }

    private let trace: HeartRateTrace
    private let sets: [ClosedRange<Double>]
    private let part: Part?
    private let pick: (Double) -> Void

    @State private var width: CGFloat = 0
    /// Where a finger on it is.
    @State private var finger: Double?
    private var room = HeartRateRoom()
    @ScaledMetric(relativeTo: .subheadline) private var labelHeight: CGFloat = 20
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale

    public init(
        _ trace: HeartRateTrace,
        sets: [ClosedRange<Double>],
        part: Part?,
        pick: @escaping (Double) -> Void,
    ) {
        self.init(trace, sets: sets, part: part, finger: nil, pick: pick)
    }

    /// With a finger on it, for a picture of that.
    init(
        _ trace: HeartRateTrace,
        sets: [ClosedRange<Double>],
        part: Part?,
        finger: Double?,
        pick: @escaping (Double) -> Void,
    ) {
        self.trace = trace
        self.sets = sets
        self.part = part
        self.pick = pick
        _finger = State(initialValue: finger)
    }

    /// The line starts at the page's own edge, with only its own width to keep whole.
    private static let side = FinishedChartMetrics.set / 2

    /// Room over the line for the number over its highest.
    private var insets: EdgeInsets {
        var insets = room.insets
        insets.top = labelHeight + Spacing.xs
        return insets
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HeartRateHeading(figures: trace.figures)
            plot
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(trace.spoken)
        .accessibilityIdentifier("finished.chart")
    }

    private var plot: some View {
        let insets = insets
        return ZStack(alignment: .topLeading) {
            bands
            HeartRateGrid(lines: trace.lines, insets: insets, digit: room.digit)
            HeartRateShape(runs: trace.runs, side: Self.side)
                .stroke(.pp(.textPrimary), style: HeartRatePlot.stroke(HeartRateMetrics.line))
                .padding(insets)
            setStretches
            mark
        }
        .frame(height: FinishedChartMetrics.line + insets.top + insets.bottom)
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
        .contentShape(.rect)
        .modifier(HeartRateTouch(
            trailing: insets.trailing,
            side: Self.side,
            pick: { place in
                let place = min(max(place, 0), 1)
                finger = place
                pick(place)
            },
            lift: { finger = nil },
            forget: { finger = nil },
        ))
    }

    /// Where the line is drawn, from the plot's corner.
    private var line: CGRect {
        CGRect(
            x: 0,
            y: 0,
            width: width,
            height: FinishedChartMetrics.line + insets.top + insets.bottom,
        )
        .inset(by: insets)
    }

    private func x(_ place: Double) -> CGFloat {
        line.point(CGPoint(x: place, y: 0), side: Self.side).x
    }

    private var bands: some View {
        ForEach(Array((part?.bands ?? []).enumerated()), id: \.offset) { _, band in
            let (start, end) = (x(band.lowerBound), x(band.upperBound))
            RoundedRectangle(cornerRadius: Radius.sm)
                .fill(.pp(.pill))
                .frame(width: max(end - start, 0) + 2 * FinishedChartMetrics.bandSide)
                .offset(x: start - FinishedChartMetrics.bandSide)
                .transition(.opacity)
        }
        .animation(reduceMotion ? .fade : .tapChange, value: part)
    }

    private var setStretches: some View {
        // Round ends, inside the stretch.
        let cap = FinishedChartMetrics.set / 2
        let across = max(line.width - 2 * Self.side, 1)
        let stretches = FinishedChartMetrics.widened(
            sets,
            to: FinishedChartMetrics.leastSet / across,
        )
        let runs = stretches.flatMap { stretch in
            trace.stretch(
                from: stretch.lowerBound + cap / across,
                to: stretch.upperBound - cap / across,
            )
        }
        return HeartRateShape(runs: runs, side: Self.side)
            .stroke(.pp(.done), style: HeartRatePlot.stroke(FinishedChartMetrics.set))
            .padding(insets)
    }

    /// The highest of the open exercise, or a dot under a finger, with the number over it: over
    /// all of the line for the finger, which can be anywhere on it.
    @ViewBuilder
    private var mark: some View {
        if let finger, let place = trace.place(at: finger) {
            let point = line.point(place, side: Self.side)
            HeartRateDot(radius: FinishedChartMetrics.dot, color: .textPrimary)
                .position(point)
            label(
                trace.beats(at: place).formatted(.number.locale(locale)) + " bpm",
                over: CGPoint(x: point.x, y: 0),
            )
        } else if let part, let highest = part.highest {
            label(part.beats, over: line.point(highest, side: Self.side))
                .animation(reduceMotion ? nil : .tapChange, value: part)
        }
    }

    private func label(_ text: String, over point: CGPoint) -> some View {
        Text(AttributedString.monoNumbers(text, font: .ppRowDetailNumber.weight(.medium)))
            .font(.ppRowDetail)
            .foregroundStyle(.pp(.textPrimary))
            .contentTransition(.identity)
            .fixedSize()
            .modifier(OverPoint(point: point, width: line.maxX))
            .allowsHitTesting(false)
    }
}

/// Centered over `point`, clear of the line there, and inside `width`.
private struct OverPoint: ViewModifier, Animatable {
    var point: CGPoint
    let width: CGFloat

    var animatableData: CGPoint.AnimatableData {
        get { point.animatableData }
        set { point.animatableData = newValue }
    }

    func body(content: Content) -> some View {
        content
            .alignmentGuide(.leading) { size in
                -min(max(point.x - size.width / 2, 0), max(width - size.width, 0))
            }
            .alignmentGuide(.top) { size in
                -max(point.y - FinishedChartMetrics.labelGap - size.height, 0)
            }
    }
}

nonisolated enum FinishedChartMetrics {
    /// How tall the line is drawn.
    static let line: CGFloat = 92
    static let set: CGFloat = 4
    /// The least of a set's stretch, so the shortest is seen.
    static let leastSet: CGFloat = 5
    static let dot: CGFloat = 5.5
    static let bandSide: CGFloat = 3
    static let labelGap: CGFloat = 7

    /// `stretches`, in order, each at least `least` long, grown about its middle, and none over
    /// the next: where two would meet, they part halfway.
    static func widened(
        _ stretches: [ClosedRange<Double>],
        to least: Double,
    ) -> [ClosedRange<Double>] {
        stretches.indices.map { index in
            let stretch = stretches[index]
            let grow = max(least - (stretch.upperBound - stretch.lowerBound), 0) / 2
            let before = index > 0 ? stretches[index - 1].upperBound : 0
            let after = index + 1 < stretches.count ? stretches[index + 1].lowerBound : 1
            let start = max(
                stretch.lowerBound - grow,
                min((before + stretch.lowerBound) / 2, stretch.lowerBound),
            )
            let end = min(
                stretch.upperBound + grow,
                max((after + stretch.upperBound) / 2, stretch.upperBound),
            )
            return start ... max(start, end)
        }
    }
}

extension HeartRateTrace {
    /// The line from `start` to `end`, a run for each stretch of it with no gap.
    nonisolated func stretch(from start: Double, to end: Double) -> [[CGPoint]] {
        guard start < end else { return [] }
        return runs.compactMap { run in
            guard let first = run.first, let last = run.last, first.x < end, last.x > start,
                  let from = Self.place(on: run, nearest: start),
                  let to = Self.place(on: run, nearest: end)
            else { return nil }
            return [from] + run.filter { from.x < $0.x && $0.x < to.x } + [to]
        }
    }

    /// Where the line is at `x`, or in a gap, the nearest it comes.
    nonisolated func place(at x: Double) -> CGPoint? {
        runs.compactMap { Self.place(on: $0, nearest: x) }
            .min { abs($0.x - x) < abs($1.x - x) }
    }

    nonisolated func beats(at place: CGPoint) -> Int {
        Int((range.lowerBound + place.y * (range.upperBound - range.lowerBound)).rounded())
    }
}
