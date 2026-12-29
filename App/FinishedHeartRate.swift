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
        let named = items.compactMap { items.extremes(of: $0.id, in: readings, on: spans) }
            .flatMap { [$0.high, $0.low] }
        guard let line = readings.line(through: named) else { return nil }
        trace = HeartRateTrace(
            runs: line.runs.map { $0.map(CGPoint.init) },
            lines: [],
            figures: [],
            range: line.range,
            spoken: "Heart rate during the workout. " + summary.spoken(locale: locale),
        )
    }

    /// The part of `item`, and its heart rates there.
    func part(of item: FinishedItem.ID) -> FinishedChart.Part? {
        guard let exercise = items.firstIndex(where: { $0.id == item }) else { return nil }
        let extremes = items.extremes(of: item, in: readings, on: spans)
        return .init(
            exercise: exercise,
            name: items[exercise].name,
            bands: items.stretches(of: item, on: spans),
            high: extremes.map { moment($0.high) },
            low: extremes.map { moment($0.low) },
            spoken: extremes.map {
                "\(items[exercise].name): \($0.spoken(locale: locale))"
            } ?? "",
        )
    }

    private func moment(_ reading: HeartRate) -> FinishedChart.Moment {
        .init(beats: reading.beats, at: readings.place(of: reading.at))
    }

    /// "High 151, low 104 beats per minute", for VoiceOver.
    func spokenBeats(of item: FinishedItem.ID) -> String? {
        items.extremes(of: item, in: readings, on: spans)?.spoken(locale: locale)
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
