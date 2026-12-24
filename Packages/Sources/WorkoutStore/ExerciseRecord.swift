import Foundation

/// Every time one exercise was done, for its own screen on Log.
public struct ExerciseRecord: Equatable, Sendable {
    /// Its sets in the period, a round done one side at a time counted once.
    public let sets: Int
    /// Days between the day it was last done and today; nil for never.
    public let daysAgo: Int?
    /// Newest first.
    public let times: [ExerciseTime]
}

/// An exercise as one workout did it, and the change from the time before.
public struct ExerciseTime: Identifiable, Equatable, Sendable {
    /// The workout session's.
    public let id: WorkoutSession.ID
    public let startedAt: Date
    /// The workout's name as it was; empty for none.
    public let workoutName: String
    public let exercise: LoggedExercise
    public let change: Change
}

extension WorkoutLog {
    public func record(
        of exercise: Exercise,
        in list: ExerciseList,
        now: Date,
        calendar: Calendar,
    ) -> ExerciseRecord {
        let done = workoutSessions.compactMap { workoutSession in
            // Asked of the sets first, so a workout without it is never grouped.
            workoutSession.sets.contains { $0.exerciseID == exercise.id }
                ? workoutSession.loggedExercises(in: list).first { $0.id == exercise.id }
                .map { (workoutSession: workoutSession, logged: $0) }
                : nil
        }
        let recent = Set(inPeriod(now: now, calendar: calendar).map(\.id))
        return ExerciseRecord(
            sets: done.filter { recent.contains($0.workoutSession.id) }
                .reduce(0) { $0 + $1.logged.rounds.count },
            daysAgo: done.first.map {
                Self.daysAgo($0.workoutSession, now: now, calendar: calendar)
            },
            times: done.enumerated().map { index, time in
                let before = index + 1 < done.count ? done[index + 1].logged.topSet : nil
                return ExerciseTime(
                    id: time.workoutSession.id,
                    startedAt: time.workoutSession.startedAt,
                    workoutName: time.workoutSession.workoutName,
                    exercise: time.logged,
                    change: time.logged.topSet.change(from: before),
                )
            },
        )
    }
}

extension ExerciseRecord {
    /// "3 sets · Last done 16 days ago", "0 sets · Not done yet".
    public func summaryText(locale: Locale = .current) -> String {
        let last = daysAgo.map { "Last done \(daysAgoText($0, locale: locale))" }
        return "\(counted(sets, "set", "sets", locale: locale)) · \(last ?? "Not done yet")"
    }
}

extension ExerciseTime {
    /// "Tue, Dec 8".
    public func dayText(locale: Locale = .current, calendar: Calendar = .current) -> String {
        startedAt.formatted(
            dateStyle(locale: locale, calendar: calendar)
                .weekday(.abbreviated).month(.abbreviated).day(),
        )
    }

    /// "Full body. Last set planned at 1:00.", the workout and what an opened workout's row notes
    /// (`LoggedExercise.detail(locale:)`), or either alone; nil for neither.
    public func detailText(locale: Locale = .current) -> String? {
        let name = workoutName.isEmpty ? nil : workoutName
        guard let note = exercise.detail(locale: locale) else { return name }
        return name.map { "\($0). \(note)" } ?? note
    }

    /// "Tuesday, December 8, Full body. Plank. Up 15 seconds. 3 sets: 45 seconds, …".
    public func spokenText(locale: Locale = .current, calendar: Calendar = .current) -> String {
        let day = startedAt.formatted(
            dateStyle(locale: locale, calendar: calendar).weekday(.wide).month(.wide).day(),
        )
        let place = workoutName.isEmpty ? day : "\(day), \(workoutName)"
        return "\(place). \(exercise.spoken(change: change, locale: locale))"
    }
}

/// "today", "yesterday", "16 days ago".
func daysAgoText(_ days: Int, locale: Locale) -> String {
    switch days {
    case ...0: "today"
    case 1: "yesterday"
    default: "\(days.localized(locale)) days ago"
    }
}
