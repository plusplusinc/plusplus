import SwiftUI

/// A heart rate on a `FinishedChart`'s axis: what it is, and how far up.
nonisolated struct HeartRateLevel: Equatable {
    enum Kind: String {
        case high
        case average = "avg"
        case low
    }

    let kind: Kind
    /// Beats a minute.
    let beats: Int
    /// How far up the chart, from 0 to 1.
    let level: Double
    /// Where across the chart its own line stops, from 0 to 1; nil for one of the whole chart's.
    var end: Double?
}

extension FinishedChart.Beats {
    /// Highest first, on `trace`'s scale.
    nonisolated func levels(on trace: HeartRateTrace) -> [HeartRateLevel] {
        [(HeartRateLevel.Kind.high, high), (.average, average), (.low, low)].map { kind, beats in
            .init(kind: kind, beats: beats, level: trace.level(of: beats))
        }
    }
}

extension FinishedChart.Part {
    /// Its highest and its lowest where they are on `trace`'s line, or only the one where they are
    /// the same.
    nonisolated func levels(on trace: HeartRateTrace) -> [HeartRateLevel] {
        [(HeartRateLevel.Kind.high, high), (.low, low?.at == high?.at ? nil : low)]
            .compactMap { kind, moment in
                guard let moment, let place = trace.place(at: moment.at) else { return nil }
                return .init(kind: kind, beats: moment.beats, level: place.y, end: place.x)
            }
    }
}

/// The labels at one side of a `FinishedChart`, "161 high", each level with its line, or as near as
/// leaves it clear of the next one's. The number is on the chart's side, and at the accessibility
/// sizes over its word. A level with an `end` has its own line to there. As the levels change they
/// glide to where they go, the numbers rolling.
struct FinishedChartAxis: View {
    let levels: [HeartRateLevel]
    /// Which side of the chart it is on.
    let edge: HorizontalEdge
    let color: ColorToken
    let insets: EdgeInsets
    /// How far in from its room's sides the line's ends are.
    var side: CGFloat = 0

    @ScaledMetric(relativeTo: .caption) private var height: CGFloat = 15
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let room = CGRect(origin: .zero, size: proxy.size).inset(by: insets)
            let isStacked = dynamicTypeSize.isAccessibilitySize
            let height = isStacked ? 2 * height : height
            let places = Self.spread(
                levels.map { room.maxY - $0.level * room.height },
                apart: height,
                in: height / 2 ... max(proxy.size.height - height / 2, height / 2),
            )
            let width = edge == .leading ? insets.leading : insets.trailing
            ForEach(Array(zip(levels, places)), id: \.0.kind) { level, y in
                if let end = level.end {
                    Lead(
                        from: CGPoint(x: room.minX - Spacing.xs, y: y),
                        to: room.point(CGPoint(x: end, y: level.level), side: side),
                        bend: room.minX,
                    )
                    .stroke(.pp(.textSecondary), style: .init(lineWidth: 1, lineJoin: .round))
                }
                label(level, isStacked: isStacked)
                    .frame(
                        width: width,
                        alignment: edge == .leading ? .leading : .trailing,
                    )
                    .position(
                        x: edge == .leading ? width / 2 : proxy.size.width - width / 2,
                        y: y,
                    )
            }
        }
        .allowsHitTesting(false)
    }

    /// From a label to a moment on the line, straight across at its level, or with the label moved
    /// off that, by a short bend beside it.
    private nonisolated struct Lead: Shape {
        var from: CGPoint
        var to: CGPoint
        let bend: CGFloat

        var animatableData: AnimatablePair<CGPoint.AnimatableData, CGPoint.AnimatableData> {
            get { .init(from.animatableData, to.animatableData) }
            set {
                from.animatableData = newValue.first
                to.animatableData = newValue.second
            }
        }

        func path(in _: CGRect) -> Path {
            Path { path in
                path.move(to: from)
                path.addLine(to: CGPoint(x: bend, y: to.y))
                path.addLine(to: to)
            }
        }
    }

    private func label(_ level: HeartRateLevel, isStacked: Bool) -> some View {
        let layout = isStacked
            ? AnyLayout(VStackLayout(
                alignment: edge == .leading ? .leading : .trailing,
                spacing: -Spacing.xxs,
            ))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.xs))
        return layout {
            Text(level.beats, format: .number)
                .font(.ppCaptionNumber)
                .contentTransition(reduceMotion ? .opacity : .numericText())
            Text(level.kind.rawValue)
                .font(.ppCaption)
        }
        .foregroundStyle(.pp(color))
        .lineLimit(1)
        .fixedSize()
    }

    /// `places`, in order from the top, moved as little as leaves each `gap` from the next, and all
    /// in `bounds`: some too near one another are spread about their middle.
    nonisolated static func spread(
        _ places: [CGFloat],
        apart gap: CGFloat,
        in bounds: ClosedRange<CGFloat>,
    ) -> [CGFloat] {
        // With each one's own room taken off, apart is only in order. Any out of order share their
        // mean.
        var groups: [(sum: CGFloat, count: Int)] = []
        for (index, place) in places.enumerated() {
            groups.append((place - CGFloat(index) * gap, 1))
            while groups.count > 1 {
                let (last, before) = (groups[groups.count - 1], groups[groups.count - 2])
                guard last.sum / CGFloat(last.count) < before.sum / CGFloat(before.count)
                else { break }
                groups.removeLast(2)
                groups.append((last.sum + before.sum, last.count + before.count))
            }
        }
        let end = max(
            bounds.upperBound - CGFloat(max(places.count - 1, 0)) * gap,
            bounds.lowerBound,
        )
        return groups
            .flatMap { Array(repeating: $0.sum / CGFloat($0.count), count: $0.count) }
            .enumerated()
            .map { min(max($1, bounds.lowerBound), end) + CGFloat($0) * gap }
    }
}

/// A line across at each of `levels`, in the room the chart's line has.
struct FinishedChartLines: View {
    let levels: [HeartRateLevel]
    let insets: EdgeInsets

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        GeometryReader { proxy in
            let room = CGRect(origin: .zero, size: proxy.size).inset(by: insets)
            ForEach(levels, id: \.kind) { level in
                Rectangle()
                    .fill(
                        contrast == .increased ? AnyShapeStyle(.pp(.rail))
                            : AnyShapeStyle(.separator),
                    )
                    .frame(width: room.width, height: 1)
                    .position(x: room.midX, y: room.maxY - level.level * room.height)
            }
        }
    }
}
