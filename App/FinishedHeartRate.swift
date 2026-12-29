import CoreGraphics
import DesignSystem
import Foundation
import WorkoutStore

/// A finished workout's heart rate as its chart draws it, and which part of it is each exercise's.
struct FinishedHeartRate {
    let trace: HeartRateTrace
    /// From when to when each exercise's sets were done, in the order of the list.
    let sets: [[ClosedRange<Double>]]
    /// The whole workout's.
    let beats: FinishedChart.Beats
    private let readings: HeartRateReadings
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
        guard let summary = readings.summary else { return nil }
        self.readings = readings
        beats = .init(high: summary.high, average: summary.average, low: summary.low)
        self.items = items
        self.locale = locale
        let spans = readings.spans(of: items.compactMap(\.logged), in: workout)
        self.spans = spans
        sets = items.map { item in
            items.spans(of: item.id, in: spans).map { $0.start ... max($0.start, $0.end) }
        }
        guard let line = readings.line else { return nil }
        // Every heart rate named: the workout's highest and lowest, and each exercise's highest.
        let named = [readings.readings] + items.map {
            items.readings(of: $0.id, in: readings, on: spans)
        }
        let highs = named.compactMap { $0.max { $0.beatsPerMinute < $1.beatsPerMinute } }
        let low = readings.readings.min { $0.beatsPerMinute < $1.beatsPerMinute }
        trace = HeartRateTrace(
            runs: line.runs.map { $0.map(CGPoint.init) },
            lines: [],
            figures: [],
            range: line.range,
            peaks: (highs + [low].compactMap(\.self)).map { readings.place(of: $0.at) },
            spoken: "Heart rate during the workout. " + summary.spoken(locale: locale),
        )
    }

    /// The part of `item`, and its heart rates there.
    func part(of item: FinishedItem.ID) -> FinishedChart.Part? {
        guard let exercise = items.firstIndex(where: { $0.id == item }) else { return nil }
        let summary = summary(of: item)
        return .init(
            exercise: exercise,
            name: items[exercise].name,
            bands: items.stretches(of: item, on: spans),
            beats: summary.map { .init(high: $0.high, average: $0.average) },
            spoken: summary.map {
                "\(items[exercise].name): \($0.spokenHigh(locale: locale))"
            } ?? "",
        )
    }

    /// What to draw with `item` open, the `opens`th time one was opened.
    func zoom(to item: FinishedItem.ID?, opens: Int) -> FinishedChart.Zoom {
        .init(
            exercise: items.firstIndex { $0.id == item },
            window: item.map { readings.window(on: $0, of: items, spans: spans) } ?? 0 ... 1,
            opens: opens,
            least: readings.leastWindow,
        ) { [readings, locale] in
            readings.timeText(at: $0, locale: locale)
        }
    }

    /// "Average 134, high 151 beats per minute", for VoiceOver.
    func spokenBeats(of item: FinishedItem.ID) -> String? {
        summary(of: item)?.spokenHigh(locale: locale)
    }

    private func summary(of item: FinishedItem.ID) -> HeartRateSummary? {
        HeartRateSummary(of: items.readings(of: item, in: readings, on: spans))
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
