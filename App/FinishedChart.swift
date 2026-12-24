import CoreGraphics
import DesignSystem
import Foundation
import WorkoutStore

/// A finished workout's heart rate as its page draws it, and which of its marks is each set's.
struct FinishedChart {
    let trace: HeartRateTrace
    let marks: [PlannedSet: Int]

    /// `finished`'s heart rate with the sets of `exercises` on it, and what each drove, `beats`;
    /// nil with too little of it to draw.
    init?(
        _ finished: FinishedWorkout,
        exercises: [LoggedExercise],
        beats: [Exercise.ID: ExerciseHeartRate],
        locale: Locale,
    ) {
        guard let line = finished.heartRateLine,
              let summary = HeartRateSummary(of: finished.heartRates)
        else { return nil }
        let sets = finished.heartRateSets(of: exercises, on: line, locale: locale)
        marks = Dictionary(
            sets.enumerated().map { ($1.set, $0) },
        ) { first, _ in first }
        trace = HeartRateTrace(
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
                beats[exercise.id].map {
                    .init(
                        id: exercise.id,
                        name: exercise.name,
                        detail: $0.detail(locale: locale),
                        spoken: $0.spoken(locale: locale),
                        stretches: $0.stretches,
                    )
                }
            },
            spoken: "Heart rate during the workout, with a mark for each set. "
                + summary.spoken(locale: locale),
        )
    }
}

extension CGPoint {
    fileprivate init(_ point: HeartRateLine.Point) {
        self.init(x: point.at, y: point.level)
    }
}
