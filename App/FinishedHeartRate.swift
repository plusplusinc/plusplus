import CoreGraphics
import DesignSystem
import Foundation
import WorkoutStore

/// A finished workout's heart rate as its chart draws it, and which part of it is each exercise's.
struct FinishedHeartRate {
    let trace: HeartRateTrace
    /// From when to when each exercise's sets were done, in the order of the list.
    let sets: [[ClosedRange<Double>]]
    private let line: HeartRateLine
    private let spans: [HeartRateSpan]
    private let items: [FinishedItem]
    private let locale: Locale

    /// `readings` with the sets of `items` on them, done from `workout`, or nil where that is
    /// gone; nil with too little of it to draw.
    init?(
        _ readings: HeartRateReadings,
        items: [FinishedItem],
        workout: Workout?,
        locale: Locale,
    ) {
        guard let line = readings.line, let summary = readings.summary else { return nil }
        self.line = line
        self.items = items
        self.locale = locale
        let spans = readings.spans(of: items.compactMap(\.logged), in: workout)
        self.spans = spans
        sets = items.map { item in
            items.spans(of: item.id, in: spans).map { $0.start ... max($0.start, $0.end) }
        }
        trace = HeartRateTrace(
            runs: line.runs.map { $0.map(CGPoint.init) },
            lines: line.marks.map {
                .init($0.beats.formatted(.number.locale(locale)), at: $0.level)
            },
            figures: summary.figures(locale: locale),
            range: line.range,
            spoken: "Heart rate during the workout. " + summary.spoken(locale: locale),
        )
    }

    /// The part of `item`, its sets and the highest it got there.
    func part(of item: FinishedItem.ID) -> FinishedChart.Part? {
        guard let exercise = items.firstIndex(where: { $0.id == item }) else { return nil }
        let highest = items.highest(of: item, on: line, in: spans)
        return .init(
            exercise: exercise,
            name: items[exercise].name,
            bands: items.stretches(of: item, on: spans),
            highest: highest.map(CGPoint.init),
            beats: highest?.beats.formatted(
                .number.precision(.fractionLength(0)).locale(locale),
            ) ?? "",
        )
    }

    /// "Highest 151 beats per minute", for VoiceOver.
    func spokenHighest(of item: FinishedItem.ID) -> String? {
        items.highest(of: item, on: line, in: spans).map {
            let beats = $0.beats.formatted(.number.precision(.fractionLength(0)).locale(locale))
            return "Highest \(beats) beats per minute"
        }
    }

    /// The exercise whose time `place` is.
    func item(at place: Double) -> FinishedItem.ID? {
        items.item(at: place, on: spans)
    }
}

extension CGPoint {
    fileprivate init(_ point: HeartRateLine.Point) {
        self.init(x: point.at, y: point.level)
    }
}
