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
}

extension FinishedChart.Beats {
    /// Highest first, on `trace`'s scale.
    nonisolated func levels(on trace: HeartRateTrace) -> [HeartRateLevel] {
        [(HeartRateLevel.Kind.high, high), (.average, average), (.low, low)].map { kind, beats in
            .init(kind: kind, beats: beats, level: trace.level(of: beats))
        }
    }
}

/// A `FinishedChart`'s lines across, one at each level, and trailing, their labels, "161 high",
/// each level with its line, or as near as leaves it clear of the next one's.
struct FinishedChartAxis: View {
    let levels: [HeartRateLevel]
    let insets: EdgeInsets

    @ScaledMetric(relativeTo: .caption) private var height: CGFloat = 15
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        GeometryReader { proxy in
            let room = CGRect(origin: .zero, size: proxy.size).inset(by: insets)
            let height = dynamicTypeSize.isAccessibilitySize ? 2 * height : height
            let places = Self.spread(
                levels.map { room.maxY - $0.level * room.height },
                apart: height,
                in: height / 2 ... max(proxy.size.height - height / 2, height / 2),
            )
            ForEach(Array(zip(levels, places)), id: \.0.kind) { level, y in
                Rectangle()
                    .fill(
                        contrast == .increased ? AnyShapeStyle(.pp(.rail))
                            : AnyShapeStyle(.separator),
                    )
                    .frame(width: room.width, height: 1)
                    .position(x: room.midX, y: room.maxY - level.level * room.height)
                HeartRateLevelLabel(kind: level.kind, beats: level.beats)
                    .frame(width: insets.trailing, alignment: .trailing)
                    .position(x: proxy.size.width - insets.trailing / 2, y: y)
            }
        }
        .allowsHitTesting(false)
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

/// "161 high", quiet; at the accessibility sizes the number over its word.
struct HeartRateLevelLabel: View {
    let kind: HeartRateLevel.Kind
    let beats: Int

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .trailing, spacing: -Spacing.xxs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.xs))
        layout {
            Text(beats, format: .number)
                .font(.ppCaptionNumber)
            Text(kind.rawValue)
                .font(.ppCaption)
        }
        .foregroundStyle(.pp(.textSecondary))
        .lineLimit(1)
        .fixedSize()
    }
}
