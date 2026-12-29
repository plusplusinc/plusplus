import CoreGraphics
import DesignSystem
import Foundation
import WorkoutStore

/// A finished workout's heart rate as its chart draws it, and each exercise's own as its row does.
struct FinishedHeartRate {
    let trace: HeartRateTrace
    let beats: FinishedChart.Beats
    private let spans: [HeartRateSpan]
    private let items: [FinishedItem]
    private let exercises: [FinishedItem.ID: ExerciseHeartRate]
    private let locale: Locale

    /// `readings` with the sets of `items` on them, done from `workout`, or nil where that is
    /// gone; nil with too little of it to draw.
    init?(
        _ readings: HeartRateReadings,
        items: [FinishedItem],
        workout: Workout?,
        locale: Locale,
    ) {
        guard let summary = readings.summary, let line = readings.line() else { return nil }
        beats = .init(high: summary.high, average: summary.average, low: summary.low)
        trace = HeartRateTrace(
            line,
            spoken: "Heart rate during the workout. " + summary.spoken(locale: locale),
        )
        self.items = items
        self.locale = locale
        let spans = readings.spans(of: items.compactMap(\.logged), in: workout)
        self.spans = spans
        exercises = Dictionary(uniqueKeysWithValues: items.compactMap { item in
            items.heartRate(of: item.id, in: readings, on: spans).map { (item.id, $0) }
        })
    }

    /// The heart rate of `item` alone; nil where too little of it was read, or it was the only one
    /// done, whose heart rate is the workout's.
    func strip(of item: FinishedItem.ID) -> HeartRateStrip? {
        guard items.count(where: { $0.logged != nil }) > 1, let own = exercises[item]
        else { return nil }
        return HeartRateStrip(
            HeartRateTrace(own.line, spoken: ""),
            sets: own.sets,
            high: own.extremes.high.beats,
            low: own.extremes.low.beats,
        )
    }

    /// "High 151, low 104 beats per minute", for VoiceOver.
    func spokenBeats(of item: FinishedItem.ID) -> String? {
        exercises[item]?.extremes.spoken(locale: locale)
    }

    /// The exercise whose time `place` is.
    func name(at place: Double) -> String? {
        let item = items.item(at: place, on: spans)
        return items.first { $0.id == item }?.name
    }
}

extension HeartRateTrace {
    fileprivate init(_ line: HeartRateLine, spoken: String) {
        self.init(
            runs: line.runs.map { $0.map { CGPoint(x: $0.at, y: $0.level) } },
            lines: [],
            figures: [],
            range: line.range,
            spoken: spoken,
        )
    }
}
