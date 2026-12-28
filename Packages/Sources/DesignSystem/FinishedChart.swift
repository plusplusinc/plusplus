import SwiftUI

/// A finished workout's heart rate, under the bar: one line from its start to its end over faint
/// lines at round heart rates. Behind the part that was the open exercise's, a gray band, more than
/// one where it was gone back to, with the highest it got there over the line; and each of its
/// sets is purple, the line's own stretch as long as the set lasted (`HeartRateStroke`). The bands
/// glide from one exercise to the next, the number riding along, as the purple fades from its sets
/// to the next one's; the
/// line itself never moves.
///
/// With no trace, not read yet, it keeps the room it will take, and what it draws fades in there.
///
/// A finger on it reads it, a dot on the line, and over the chart whose part it is in and the heart
/// rate there, as the running workout's says its sets. `follow` hears each place it is at, from 0
/// to 1, and nil once it was a scroll's after all; and `pick` where it lifted. VoiceOver reads it
/// all as one element.
public struct FinishedChart: View {
    /// The open exercise's part.
    public struct Part: Equatable, Sendable {
        let exercise: Int
        let name: String
        let bands: [ClosedRange<Double>]
        let highest: CGPoint?
        let beats: String

        /// `exercise` is which of the chart's `sets` are its own, `name` what it is called, and
        /// `highest` where on the line `beats` is, "151".
        public init(
            exercise: Int,
            name: String,
            bands: [ClosedRange<Double>],
            highest: CGPoint?,
            beats: String,
        ) {
            self.exercise = exercise
            self.name = name
            self.bands = bands
            self.highest = highest
            self.beats = beats
        }
    }

    private let trace: HeartRateTrace?
    private let sets: [[ClosedRange<Double>]]
    private let part: Part?
    private let note: String?
    private let follow: (Double?) -> Void
    private let pick: (Double) -> Void

    @State private var width: CGFloat = 0
    /// Where a finger on it is.
    @State private var finger: Double?
    private var room = HeartRateRoom()
    @ScaledMetric(relativeTo: .subheadline) private var labelHeight: CGFloat = 20
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale

    /// `sets` is from when to when each exercise's were done. `note` is said after the title where
    /// there turned out to be nothing to draw.
    public init(
        _ trace: HeartRateTrace?,
        sets: [[ClosedRange<Double>]] = [],
        part: Part?,
        note: String? = nil,
        follow: @escaping (Double?) -> Void = { _ in },
        pick: @escaping (Double) -> Void,
    ) {
        self.init(
            trace,
            sets: sets,
            part: part,
            note: note,
            finger: nil,
            follow: follow,
            pick: pick,
        )
    }

    /// With a finger on it, for a picture of that.
    init(
        _ trace: HeartRateTrace?,
        sets: [[ClosedRange<Double>]] = [],
        part: Part?,
        note: String? = nil,
        finger: Double?,
        follow: @escaping (Double?) -> Void = { _ in },
        pick: @escaping (Double) -> Void,
    ) {
        self.trace = trace
        self.sets = sets
        self.part = part
        self.note = note
        self.follow = follow
        self.pick = pick
        _finger = State(initialValue: finger)
    }

    /// The line starts at the page's own edge, with only its own width to keep whole.
    private static let side = HeartRateMetrics.line / 2

    /// How tall the line is drawn: at the accessibility sizes taller, beside its larger labels.
    private var lineHeight: CGFloat {
        dynamicTypeSize.isAccessibilitySize ? FinishedChartMetrics.tallLine : FinishedChartMetrics
            .line
    }

    /// Room over the line for the number over its highest.
    private var insets: EdgeInsets {
        var insets = room.insets
        insets.top = labelHeight + Spacing.xs
        return insets
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HeartRateHeading(
                title: note.map { "\(HeartRateHeading.usualTitle): \($0)" }
                    ?? HeartRateHeading.usualTitle,
                figures: trace?.figures ?? [],
                room: trace?.figures ?? Self.unread,
                picked: read,
            )
            plot
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            trace?.spoken ?? HeartRateHeading
                .usualTitle + (note.map { ": \($0)" } ?? ""),
        )
        .accessibilityIdentifier("finished.chart")
    }

    /// What is under a finger: whose part it is in, and the heart rate there.
    private var read: HeartRateTrace.Mark? {
        guard let finger, let trace, let place = trace.place(at: finger) else { return nil }
        let name = part?.name ?? HeartRateHeading.usualTitle
        return .init(
            id: part?.exercise ?? -1,
            exercise: name,
            name: name,
            detail: trace.beats(at: place).formatted(.number.locale(locale)) + " bpm",
            spoken: "",
            at: place,
        )
    }

    /// As long as figures come, for the room they take.
    private static let unread = ["low 100", "avg 100", "high 100"]

    private var plot: some View {
        let insets = insets
        return ZStack(alignment: .topLeading) {
            if let trace {
                ZStack(alignment: .topLeading) {
                    highlight
                    HeartRateGrid(lines: trace.lines, insets: insets, digit: room.digit)
                    HeartRateStroke(trace: trace, sets: sets, open: part?.exercise, side: Self.side)
                        .padding(insets)
                }
                .animation(.fade, value: part?.exercise)
                .transition(.opacity)
                // Outside that animation, so it is always right at the finger.
                dot(on: trace)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: lineHeight + insets.top + insets.bottom)
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
        .contentShape(.rect)
        .modifier(HeartRateTouch(
            trailing: insets.trailing,
            side: Self.side,
            pick: { place in
                guard trace != nil else { return }
                let place = min(max(place, 0), 1)
                finger = place
                follow(place)
            },
            lift: {
                finger.map(pick)
                finger = nil
            },
            forget: {
                finger = nil
                follow(nil)
            },
        ))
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

    private func x(_ place: Double) -> CGFloat {
        line.point(CGPoint(x: place, y: 0), side: Self.side).x
    }

    /// The open exercise's bands, and the number over its highest, which rides with its band,
    /// turning into the next exercise's on the way.
    private var highlight: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array((part?.bands ?? []).enumerated()), id: \.offset) { _, band in
                let (start, end) = (x(band.lowerBound), x(band.upperBound))
                RoundedRectangle(cornerRadius: Radius.sm)
                    .fill(.pp(.pill))
                    .frame(width: max(end - start, 0) + 2 * FinishedChartMetrics.bandSide)
                    .offset(x: start - FinishedChartMetrics.bandSide)
                    .transition(.opacity)
            }
            if let part, let highest = part.highest {
                let band = part.bands.first { $0.contains(highest.x) } ?? highest.x ... highest.x
                label(
                    part.beats,
                    over: line.point(highest, side: Self.side),
                    from: x(band.lowerBound),
                    to: x(band.upperBound),
                )
                .transition(.opacity)
                // Out of a finger's way, still riding.
                .animation(.quickChange) { $0.opacity(finger == nil ? 1 : 0) }
            }
        }
        // With Reduce Motion one goes where it is as the other comes.
        .id(reduceMotion ? part?.exercise : nil)
        .transition(.opacity)
        .animation(reduceMotion ? .fade : .tapChange, value: part)
    }

    /// Where a finger is.
    @ViewBuilder
    private func dot(on trace: HeartRateTrace) -> some View {
        if let finger, let place = trace.place(at: finger) {
            HeartRateDot(radius: FinishedChartMetrics.dot, color: .textPrimary)
                .position(line.point(place, side: Self.side))
        }
    }

    private func label(
        _ text: String,
        over point: CGPoint,
        from start: CGFloat,
        to end: CGFloat,
    ) -> some View {
        Text(AttributedString.monoNumbers(text, font: .ppRowDetailNumber.weight(.medium)))
            .font(.ppRowDetail)
            .foregroundStyle(.pp(.textPrimary))
            .contentTransition(reduceMotion ? .opacity : .numericText())
            .fixedSize()
            .modifier(OverPoint(
                point: point,
                start: start,
                end: end,
                width: line.maxX,
            ))
            .allowsHitTesting(false)
    }
}

/// Centered over `point`, clear of the line there, and inside its `band`, or over the middle of one
/// too narrow, and `width`.
private struct OverPoint: ViewModifier, Animatable {
    var point: CGPoint
    /// Where its band starts and ends.
    var start: CGFloat
    var end: CGFloat
    let width: CGFloat

    var animatableData: AnimatablePair<
        CGPoint.AnimatableData,
        AnimatablePair<CGFloat, CGFloat>,
    > {
        get { .init(point.animatableData, .init(start, end)) }
        set {
            point.animatableData = newValue.first
            (start, end) = (newValue.second.first, newValue.second.second)
        }
    }

    func body(content: Content) -> some View {
        content
            .alignmentGuide(.leading) { size in
                -min(max(middle(of: size.width) - size.width / 2, 0), max(width - size.width, 0))
            }
            .alignmentGuide(.top) { size in
                -max(point.y - FinishedChartMetrics.labelGap - size.height, 0)
            }
    }

    private func middle(of label: CGFloat) -> CGFloat {
        let inset = FinishedChartMetrics.labelSide + label / 2
        let (first, last) = (start + inset, end - inset)
        return first <= last ? min(max(point.x, first), last) : (first + last) / 2
    }
}

nonisolated enum FinishedChartMetrics {
    /// How tall the line is drawn.
    static let line: CGFloat = 92
    static let tallLine: CGFloat = 184
    static let dot: CGFloat = 5.5
    static let bandSide: CGFloat = 3
    static let labelGap: CGFloat = 7
    static let labelSide = Spacing.xs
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

#Preview {
    let trace = HeartRateTrace(
        runs: [(0 ... 60).map { .init(x: Double($0) / 60, y: 0.5 + sin(Double($0)) / 3) }],
        lines: [.init("120", at: 0.3), .init("140", at: 0.7)],
        figures: ["low 106", "avg 123", "high 151"],
        spoken: "",
    )
    FinishedChart(
        trace,
        sets: [[0.1 ... 0.2, 0.3 ... 0.42]],
        part: .init(
            exercise: 0,
            name: "Pull-up",
            bands: [0 ... 0.45],
            highest: trace.place(at: 0.13),
            beats: "151",
        ),
    ) { _ in }
        .padding(Spacing.md)
        .background(Color.pp(.background))
}
