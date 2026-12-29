import SwiftUI

/// A `FinishedChart` as it is drawn, with a finger on it or not.
struct FinishedPlot: View {
    let trace: HeartRateTrace?
    let beats: FinishedChart.Beats?
    let sets: [[ClosedRange<Double>]]
    let part: FinishedChart.Part?
    let note: String?
    let follow: (Double?) -> Void
    let pick: (Double) -> Void

    @State private var width: CGFloat = 0
    /// Where a finger on it is.
    @State private var finger: Double?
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
        note: String?,
        finger: Double?,
        follow: @escaping (Double?) -> Void,
        pick: @escaping (Double) -> Void,
    ) {
        self.trace = trace
        self.beats = beats
        self.sets = sets
        self.part = part
        self.note = note
        self.follow = follow
        self.pick = pick
        _finger = State(initialValue: finger)
    }

    private static let side = HeartRateMetrics.line / 2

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
        VStack(alignment: .leading, spacing: Spacing.xs) {
            heading
            plot
        }
    }

    /// Over the axis, a heart, for what its numbers count; with a finger on the line, whose part it
    /// is on and the heart rate there; and where there is no line, that.
    private var heading: some View {
        ZStack(alignment: .leading) {
            // Unseen, for its height.
            Text(verbatim: "0").font(.ppRowTitle).hidden()
            if let read {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    // A name too long is a little smaller rather than cut.
                    Text(read.name)
                        .font(.ppRowTitle)
                        .minimumScaleFactor(0.75)
                    Spacer(minLength: 0)
                    Text(AttributedString.monoNumbers(read.beats, font: .ppRowDetailNumber))
                        .font(.ppRowDetail)
                        .layoutPriority(1)
                }
                // At once, to keep up with the finger.
                .transition(.identity)
            } else if let note, trace == nil {
                Text(note)
                    .font(.ppRowDetail)
                    .foregroundStyle(.pp(.textSecondary))
                    .transition(.opacity)
            } else if trace != nil {
                Image(systemName: "heart.fill")
                    .font(.ppCaption)
                    .foregroundStyle(.pp(.textSecondary))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .transition(.opacity)
            }
        }
        .foregroundStyle(.pp(.textPrimary))
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .transaction(value: finger == nil) { $0.animation = nil }
        .animation(.fade, value: note)
    }

    /// What is under a finger.
    private var read: (name: String, beats: String)? {
        guard let finger, let trace, let place = trace.place(at: finger) else { return nil }
        return (
            part?.name ?? "",
            trace.beats(at: place).formatted(.number.locale(locale)) + " bpm",
        )
    }

    private var plot: some View {
        let insets = insets
        return ZStack(alignment: .topLeading) {
            if let trace {
                ZStack(alignment: .topLeading) {
                    highlight(on: trace)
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
                    HeartRateStroke(trace: trace, sets: sets, open: part?.exercise, side: Self.side)
                        .padding(insets)
                }
                .transition(.opacity)
                // Outside any animation, so it is always right at the finger.
                dot(on: trace)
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

    /// The open exercise's bands, its levels across them, and those on its axis.
    private func highlight(on trace: HeartRateTrace) -> some View {
        let levels = part?.beats?.levels(on: trace) ?? []
        let end = part?.bands.map(\.upperBound).max().map { x($0) } ?? line.minX
        return ZStack(alignment: .topLeading) {
            // Fainter from the axis to the bands, so each label leads to its line.
            ForEach(levels, id: \.kind) { level in
                Rectangle()
                    .fill(.pp(.rail))
                    .frame(width: max(end - line.minX, 0), height: 1)
                    .offset(x: line.minX, y: line.maxY - level.level * line.height - 0.5)
            }
            ForEach(Array((part?.bands ?? []).enumerated()), id: \.offset) { _, band in
                let start = x(band.lowerBound) - FinishedChartMetrics.bandSide
                let end = x(band.upperBound) + FinishedChartMetrics.bandSide
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: Radius.sm)
                        .fill(.pp(.pill))
                    ForEach(levels, id: \.kind) { level in
                        Rectangle()
                            .fill(.pp(.textSecondary))
                            .frame(height: 1)
                            .offset(y: line.maxY - level.level * line.height - 0.5)
                    }
                }
                .frame(width: max(end - start, 0))
                .offset(x: start)
                .transition(.opacity)
            }
            FinishedChartAxis(
                levels: levels,
                edge: .leading,
                color: .textPrimary,
                insets: insets,
            )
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
}
