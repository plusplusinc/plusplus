import Foundation

extension LiveWorkout {
    /// The set's numbers as the current exercise shows them, but for a time of a minute or
    /// more, whose "1:00" needs no "min": only what follows it, "per side", if anything. A time
    /// of an hour or more reads with its hours, "1:00:00", as its count does.
    func activityFigures(
        of item: WorkoutExercise,
        side: Side?,
        locale: Locale,
    ) -> [WorkoutActivityState.Figure] {
        item.shownFigures(side: side, locale: locale, namesMinutes: false)
            .enumerated()
            .map { index, figure in
                guard index == 0, case let .time(seconds) = item.plan.target, seconds >= 3600
                else { return .init(number: figure.number, unit: figure.unit) }
                let hours = Duration.seconds(seconds)
                    .formatted(.time(pattern: .hourMinuteSecond).locale(locale))
                return .init(number: hours, unit: figure.unit)
            }
    }

    /// What follows `set` as the workout screen's caption line says it
    /// (`follower(of:after:)`), from a set's first side what follows its last, as its room is
    /// kept there. With no rest after it, the set that follows: another exercise's by name, a
    /// superset's next member's in the same round or the next, or the same exercise's next set
    /// by its numbers.
    func activityNext(
        after set: PlannedSet,
        locale: Locale,
    ) -> WorkoutActivityState.Next? {
        let last = set.lastSide ?? set
        let earlier = set.lastSide == nil ? [] : [set]
        switch follower(of: last, after: earlier) {
        case .lastSet:
            return .init(label: nil, text: String(localized: "last set"))
        case let .rest(seconds):
            let clock = SetTarget.clock(seconds, locale: locale)
            return .named(String(localized: "rest \(clock)"))
        case nil:
            let done = Set(workoutSession.sets.map(\.planned)).union(earlier).union([last])
            guard let following = workout.nextSet(notIn: done, jump: workoutSession.jump),
                  let item = row(of: following)
            else { return nil }
            guard following.row == last.row else { return .named(item.exercise.name) }
            let figures = activityFigures(
                of: item.at(following, in: self),
                side: following.side,
                locale: locale,
            )
            return .named(WorkoutActivityState.text(of: figures))
        }
    }
}
