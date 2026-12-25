import CoreGraphics
import DesignSystem
import Foundation
import WorkoutStore

/// A finished workout's heart rate as its page draws it: the chart, and what each exercise and
/// set says of it.
struct FinishedHeartRate {
    let chart: HeartRateTrace
    let beats: [Exercise.ID: HeartRateBeats.Exercise]

    /// `heartRate` with the sets of `exercises` on it, done from `workout`, or nil where that is
    /// gone; nil with too little of it to draw.
    init?(
        _ heartRate: HeartRateReadings,
        exercises: [LoggedExercise],
        workout: Workout?,
        locale: Locale,
    ) {
        guard let line = heartRate.line, let summary = heartRate.summary else { return nil }
        let sets = heartRate.sets(of: exercises, on: line, locale: locale)
        beats = HeartRateBeats(sets).exercises
        chart = HeartRateTrace(
            runs: line.runs.map { $0.map(CGPoint.init) },
            lines: line.marks.map {
                .init($0.beats.formatted(.number.locale(locale)), at: $0.level)
            },
            figures: summary.figures(locale: locale),
            marks: sets.enumerated().map { index, set in
                .init(
                    id: index,
                    exercise: set.exercise,
                    name: set.name,
                    detail: set.detail(locale: locale),
                    spoken: set.spoken(locale: locale),
                    at: CGPoint(x: set.at, y: set.level),
                )
            },
            times: heartRate.times(of: exercises, in: workout).map {
                .init(
                    exercise: $0.name,
                    set: "set " + $0.set.formatted(.number.locale(locale)),
                    start: $0.start,
                )
            },
            range: line.range,
            spoken: "Heart rate during the workout. " + summary.spoken(locale: locale),
        )
    }
}

extension CGPoint {
    fileprivate init(_ point: HeartRateLine.Point) {
        self.init(x: point.at, y: point.level)
    }
}
