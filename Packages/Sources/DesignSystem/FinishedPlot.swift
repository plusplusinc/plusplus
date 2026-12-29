import SwiftUI

/// A `FinishedChart` as it is drawn, with a finger on it or not.
struct FinishedPlot: View {
    let trace: HeartRateTrace?
    let beats: FinishedChart.Beats?
    let note: String?
    let name: (Double) -> String?

    /// Where a finger on it is.
    @State private var finger: Double?
    @ScaledMetric(relativeTo: .caption) private var digit: CGFloat = 12
    /// How wide "100 high" is, and "100" over "high".
    @ScaledMetric(relativeTo: .caption) private var label: CGFloat = 52
    @ScaledMetric(relativeTo: .caption) private var stackedLabel: CGFloat = 26
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.locale) private var locale

    init(
        trace: HeartRateTrace?,
        beats: FinishedChart.Beats?,
        note: String?,
        finger: Double?,
        name: @escaping (Double) -> String?,
    ) {
        self.trace = trace
        self.beats = beats
        self.note = note
        self.name = name
        _finger = State(initialValue: finger)
    }

    private static let side = HeartRateMetrics.line / 2

    private var lineHeight: CGFloat {
        dynamicTypeSize.isAccessibilitySize ? FinishedChartMetrics.tallLine
            : FinishedChartMetrics.line
    }

    /// The axis's room trailing, and half a label's over and under the line.
    private var insets: EdgeInsets {
        EdgeInsets(
            top: digit / 2 + Spacing.xxs,
            leading: 0,
            bottom: digit / 2 + Spacing.xxs,
            trailing: (dynamicTypeSize.isAccessibilitySize ? stackedLabel : label) + Spacing.sm,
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
            name(finger) ?? "",
            trace.beats(at: place).formatted(.number.locale(locale)) + " bpm",
        )
    }

    private var plot: some View {
        let insets = insets
        return ZStack(alignment: .topLeading) {
            if let trace {
                ZStack(alignment: .topLeading) {
                    if let beats {
                        FinishedChartAxis(levels: beats.levels(on: trace), insets: insets)
                    }
                    HeartRateShape(runs: trace.runs, side: Self.side)
                        .stroke(
                            .pp(.textPrimary),
                            style: HeartRatePlot.stroke(HeartRateMetrics.line),
                        )
                        .padding(insets)
                }
                .transition(.opacity)
                dot(on: trace)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: lineHeight + insets.top + insets.bottom)
        .contentShape(.rect)
        .modifier(HeartRateTouch(
            trailing: insets.trailing,
            side: Self.side,
            pick: { place in
                guard trace != nil else { return }
                finger = min(max(place, 0), 1)
            },
            lift: { finger = nil },
            forget: { finger = nil },
        ))
    }

    /// Where a finger is.
    @ViewBuilder
    private func dot(on trace: HeartRateTrace) -> some View {
        if let finger, let place = trace.place(at: finger) {
            GeometryReader { proxy in
                HeartRateDot(radius: FinishedChartMetrics.dot, color: .textPrimary)
                    .position(
                        CGRect(origin: .zero, size: proxy.size).inset(by: insets)
                            .point(place, side: Self.side),
                    )
            }
        }
    }
}
