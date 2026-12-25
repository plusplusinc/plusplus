import SwiftUI

/// A finished workout's heart rate, from its start, leading, to its end, trailing: one line over
/// faint lines at round heart rates with their numbers (`HeartRateGrid`), under "Heart rate" and
/// its lowest, average, and highest. Whatever the page does under it, it stays the same.
///
/// A finger held on it reads it: a thin line and a dot where the finger is, and over it, in place
/// of
/// the title and the figures, whose time that was, "Dumbbell row, set 2", and "150 bpm", with a
/// tick
/// from one set to the next. All of it goes as the finger lifts.
///
/// It draws itself once, from the start to the end; with Reduce Motion it is there already.
/// VoiceOver reads it as one element and steps through its sets with a swipe up or down.
public struct HeartRateChart: View {
    private let trace: HeartRateTrace
    /// The set VoiceOver has stepped to.
    @State private var stepped: HeartRateTrace.Mark.ID?
    @State private var isDrawn = false
    /// What the finger on it reads.
    @State private var reading: HeartRateReading?
    private var room = HeartRateRoom()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale

    /// `readingAt` has a finger on it there, for a picture of that.
    init(_ trace: HeartRateTrace, readingAt x: Double? = nil) {
        self.trace = trace
        _reading = State(initialValue: x.flatMap(trace.reading(at:)))
    }

    /// How long it takes to draw: unhurried, as nothing waits on it.
    private static let drawing = 0.9

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HeartRateHeading(figures: trace.figures)
                .opacity(reading == nil ? 1 : 0)
                .overlay(alignment: .leadingFirstTextBaseline) {
                    if let reading {
                        ReadingLine(
                            time: trace.times[reading.time],
                            beats: reading.beats.formatted(.number.locale(locale)) + " bpm",
                        )
                    }
                }
            plot
        }
        .sensoryFeedback(.picked, trigger: reading?.time) { $0 != nil && $1 != nil }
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

    /// Its line starts at the page's own edge, with only its own width to keep whole.
    private static let side = HeartRateMetrics.line / 2

    private var plot: some View {
        HeartRateShape(runs: trace.runs, side: Self.side)
            .stroke(.pp(.textPrimary), style: HeartRatePlot.stroke(HeartRateMetrics.line))
            .padding(room.insets)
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
            .overlay {
                if let reading {
                    finger(at: reading.place)
                }
            }
            .frame(height: HeartRateMetrics.height + room.insets.top + room.insets.bottom)
            .contentShape(.rect)
            .modifier(HeartRateTouch(
                trailing: room.insets.trailing,
                side: Self.side,
                pick: { reading = trace.reading(at: $0) },
                lift: { reading = nil },
                forget: { reading = nil },
            ))
            .onAppear { isDrawn = true }
    }

    private func finger(at place: CGPoint) -> some View {
        GeometryReader { proxy in
            let room = CGRect(origin: .zero, size: proxy.size).inset(by: room.insets)
            let point = room.point(place, side: Self.side)
            Rectangle()
                .fill(.pp(.textSecondary))
                .frame(width: 1, height: proxy.size.height)
                .position(x: point.x, y: proxy.size.height / 2)
            HeartRateDot(radius: HeartRateMetrics.dot(of: 0), color: .textPrimary)
                .position(point)
        }
        .allowsHitTesting(false)
    }
}

/// Whose time a finger on the chart is in, and the heart rate there, on one line, at the size of
/// the exercises' names below: a long name is cut before the set and the heart rate are, or at the
/// accessibility sizes wraps, both under it.
private struct ReadingLine: View {
    let time: HeartRateTrace.Time
    let beats: String

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let rate = Text(AttributedString.monoNumbers(beats, font: .ppRowTitleNumber))
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 0) {
                    Text(time.exercise).lineLimit(2)
                    Text(AttributedString.monoNumbers(
                        "\(time.set.localizedCapitalized), \(beats)",
                        font: .ppRowTitleNumber,
                    ))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text(time.exercise).lineLimit(1)
                    Text(AttributedString.monoNumbers(
                        ", \(time.set)",
                        font: .ppRowTitleNumber,
                    ))
                    .fixedSize()
                    Spacer(minLength: Spacing.md)
                    rate.fixedSize()
                }
            }
        }
        .font(.ppRowTitle)
        .foregroundStyle(.pp(.textPrimary))
        // Under a finger at once.
        .transaction { $0.animation = nil }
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
        spoken: "Heart rate",
    )
    VStack(spacing: Spacing.xl) {
        HeartRateChart(trace)
    }
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
