import CoreGraphics
import DesignSystem
import Foundation
import WorkoutStore

/// A finished workout's heart rate as its page draws it: the average in its figures, the chart
/// that opens, the line down its list, and what each exercise and set says of it.
struct FinishedHeartRate {
    let average: Int
    let chart: HeartRateTrace
    /// Nil with one exercise, which the chart alone tells more of, or no set on the line.
    let side: HeartRateSideTrace?
    let levels: [Exercise.ID: HeartRateLevels.Exercise]

    /// `heartRate` with the sets of `exercises` on it; nil with too little of it to draw.
    init?(_ heartRate: HeartRateReadings, exercises: [LoggedExercise], locale: Locale) {
        guard let line = heartRate.line, let summary = heartRate.summary else { return nil }
        average = summary.average
        let sets = heartRate.sets(of: exercises, on: line, locale: locale)
        let stretches = heartRate.byExercise()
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
            exercises: exercises.compactMap { exercise in
                stretches[exercise.id].map { .init(id: exercise.id, stretches: $0) }
            },
            spoken: "Heart rate during the workout, with a mark for each set. "
                + summary.spoken(locale: locale),
        )
        let levels = heartRate.levels(of: exercises)?.exercises ?? [:]
        self.levels = levels
        side = exercises.count < 2 || levels.isEmpty ? nil : HeartRateSideTrace(
            exercises.compactMap { exercise in
                levels[exercise.id].map { .init(exercise, at: $0) }
            },
        )
    }
}

extension HeartRateSideTrace.Exercise {
    fileprivate init(_ exercise: LoggedExercise, at level: HeartRateLevels.Exercise) {
        let places = Dictionary(
            exercise.rounds.enumerated().map { ($1.sides[0].planned.wholeSet, $0) },
        ) { first, _ in first }
        self.init(
            id: exercise.id,
            level: level.level,
            sets: level.sets.compactMap { set in
                places[set.set].map { .init(index: $0, level: set.level, dip: set.dip) }
            },
        )
    }
}

extension CGPoint {
    fileprivate init(_ point: HeartRateLine.Point) {
        self.init(x: point.at, y: point.level)
    }
}
