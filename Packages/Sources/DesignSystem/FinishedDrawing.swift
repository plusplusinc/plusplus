import SwiftUI

/// A `FinishedChart`'s line in the part of the workout its `window` is, with what is the open
/// exercise's: its bands, its high and average across them and on the axis, and its sets' purple.
///
/// Worked out frame by frame as another exercise opens, so the line stretching, the bands, and the
/// levels stay together.
struct FinishedDrawing: View, Animatable {
    let trace: HeartRateTrace
    let detail: HeartRateDetail
    let sets: [[ClosedRange<Double>]]
    let part: FinishedChart.Part?
    /// The whole workout's levels.
    let levels: [HeartRateLevel]
    let insets: EdgeInsets
    private var moving: Moving

    nonisolated var animatableData: Moving {
        get { moving }
        set { moving = newValue }
    }

    init(
        trace: HeartRateTrace,
        detail: HeartRateDetail,
        sets: [[ClosedRange<Double>]],
        part: FinishedChart.Part?,
        levels: [HeartRateLevel],
        window: ChartWindow,
        insets: EdgeInsets,
    ) {
        self.trace = trace
        self.detail = detail
        self.sets = sets
        self.part = part
        self.levels = levels
        self.insets = insets
        moving = Moving(
            window: window,
            levels: part?.beats?.levels(on: trace).map(\.level) ?? [],
            bands: part?.bands ?? [],
        )
    }

    /// The line starts at its room's own edge, with only its own width to keep whole.
    static let side = HeartRateMetrics.line / 2

    var body: some View {
        let window = moving.window
        ZStack(alignment: .topLeading) {
            GeometryReader { proxy in
                behind(CGRect(origin: .zero, size: proxy.size).inset(by: insets))
            }
            HeartRateStroke(
                trace: HeartRateTrace(
                    runs: detail.drawn(in: window),
                    lines: [],
                    figures: [],
                    spoken: "",
                ),
                sets: sets.map { sets in
                    sets.compactMap { set in
                        set.upperBound < window.lower || set.lowerBound > window.upper ? nil
                            : window.share(of: set.lowerBound) ... window.share(of: set.upperBound)
                    }
                },
                open: part?.exercise,
                side: Self.side,
            )
            // Cut off where the axes begin, and whole at the top and bottom.
            .mask { Rectangle().padding(.vertical, -HeartRateMetrics.line) }
            .padding(insets)
        }
    }

    /// The open exercise's bands, the workout's levels, which show through them so each number at
    /// the side has its line however far it is zoomed, and the exercise's own.
    @ViewBuilder
    private func behind(_ line: CGRect) -> some View {
        let bands = moving.bands(in: line)
        let own = ownLevels
        if part != nil {
            Bands(bands: bands, corner: Radius.sm).fill(.pp(.pill))
                .transition(.opacity)
        }
        FinishedChartLines(levels: levels, insets: insets)
        if !own.isEmpty {
            // Fainter from the axis to the bands, so each label leads to its line.
            Across(levels: own.map(\.level), line: line, spans: bands.last.map {
                [line.minX ... max($0.upperBound, line.minX)]
            } ?? []).fill(.pp(.rail))
            Across(levels: own.map(\.level), line: line, spans: bands)
                .fill(.pp(.textSecondary))
            FinishedChartAxis(
                levels: own,
                edge: .leading,
                color: .textPrimary,
                insets: insets,
            )
            .transition(.opacity)
        }
    }

    private var ownLevels: [HeartRateLevel] {
        zip(part?.beats?.levels(on: trace) ?? [], moving.levels).map {
            .init(kind: $0.kind, beats: $0.beats, level: $1)
        }
    }

    /// One shape for them all, where two are over each other as they part or meet.
    private nonisolated struct Bands: Shape {
        let bands: [ClosedRange<CGFloat>]
        let corner: CGFloat

        func path(in rect: CGRect) -> Path {
            var path = Path()
            for band in bands {
                path = path.union(Path(
                    roundedRect: CGRect(
                        x: band.lowerBound,
                        y: 0,
                        width: band.upperBound - band.lowerBound,
                        height: rect.height,
                    ),
                    cornerRadius: min(corner, (band.upperBound - band.lowerBound) / 2),
                ))
            }
            return path
        }
    }

    /// Hairlines at `levels`, each over `spans`.
    private nonisolated struct Across: Shape {
        let levels: [Double]
        let line: CGRect
        let spans: [ClosedRange<CGFloat>]

        func path(in _: CGRect) -> Path {
            var path = Path()
            for level in levels {
                for span in spans {
                    path.addRect(CGRect(
                        x: span.lowerBound,
                        y: line.maxY - level * line.height - 0.5,
                        width: span.upperBound - span.lowerBound,
                        height: 1,
                    ))
                }
            }
            return path
        }
    }
}

extension FinishedDrawing {
    /// What moves from one exercise to the next, as one list of numbers: the window, the exercise's
    /// levels, and where its bands start and end.
    nonisolated struct Moving: VectorArithmetic {
        private var numbers: [Double]

        private static let bandsFrom = 4
        /// More bands than this are one from the last of these on.
        private static let mostBands = 6

        init(window: ChartWindow, levels: [Double], bands: [ClosedRange<Double>]) {
            var kept = Array(bands.prefix(Self.mostBands))
            if let last = bands.last, let end = kept.last {
                kept[kept.count - 1] = end.lowerBound ... last.upperBound
                // Always as many, those there aren't over the last, so each has one to go to.
                kept += Array(repeating: kept[kept.count - 1], count: Self.mostBands - kept.count)
            }
            numbers = [window.lower, window.upper] + (levels + [0, 0]).prefix(2)
                + kept.flatMap { [$0.lowerBound, $0.upperBound] }
        }

        private init(_ numbers: [Double]) {
            self.numbers = numbers
        }

        var window: ChartWindow {
            numbers.count < 2 ? .whole : ChartWindow(numbers[0] ... max(numbers[0], numbers[1]))
        }

        var levels: [Double] {
            Array(numbers.dropFirst(2).prefix(2))
        }

        /// The bands seen in `line`, from where to where across it, a little wider than what they
        /// are of.
        func bands(in line: CGRect) -> [ClosedRange<CGFloat>] {
            let wide = FinishedChartMetrics.bandSide
            let bands = Array(numbers.dropFirst(Self.bandsFrom))
            return stride(from: 0, to: bands.count - 1, by: 2).compactMap { index in
                let ends = [bands[index], bands[index + 1]].map {
                    line.point(
                        CGPoint(x: window.share(of: $0), y: 0),
                        side: FinishedDrawing.side,
                    ).x
                }
                let start = max(ends[0] - wide, line.minX - wide)
                let end = min(ends[1] + wide, line.maxX + wide)
                return start < end ? start ... end : nil
            }
        }

        static let zero = Self([])

        var magnitudeSquared: Double {
            numbers.reduce(0) { $0 + $1 * $1 }
        }

        mutating func scale(by factor: Double) {
            numbers = numbers.map { $0 * factor }
        }

        static func + (one: Self, other: Self) -> Self {
            combined(one, other, +)
        }

        static func - (one: Self, other: Self) -> Self {
            combined(one, other, -)
        }

        /// One with fewer numbers, as `zero` is, has none of the rest.
        private static func combined(
            _ one: Self,
            _ other: Self,
            _ combine: (Double, Double) -> Double,
        ) -> Self {
            Self((0 ..< max(one.numbers.count, other.numbers.count)).map { index in
                combine(
                    index < one.numbers.count ? one.numbers[index] : 0,
                    index < other.numbers.count ? other.numbers[index] : 0,
                )
            })
        }
    }
}
