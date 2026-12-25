import Foundation

// How an exercise stands in a finished workout's list, in a word or two, against its plan or the
// last time, and in a sentence once it is open.

/// Which way an exercise went, and by how much: "10 lb over", "3 reps short", "up 5 lb".
public struct StandingNote: Equatable, Sendable {
    public let text: String
    public let against: AgainstPlan
}

/// Words, and as VoiceOver says them.
public struct ReviewText: Equatable, Sendable {
    public let text: String
    public let spoken: String
}

extension LoggedExercise {
    /// How its sets went against their plan: "10 lb over", the farthest any went from its weight;
    /// with every weight as planned, all of them together, "3 reps short", "15s over". Nil with
    /// that as planned. A set done a side at a time counts as its lesser side, as in
    /// `doneText(locale:)`.
    public func planNote(locale: Locale = .current) -> StandingNote? {
        let gains = rounds.compactMap { round -> (gain: Gain, isMore: Bool)? in
            switch round.topSet.change(from: TopSet(round.planned)) {
            case let .up(gain): (gain, true)
            case let .down(gain): (gain, false)
            case .first, .same, .changed: nil
            }
        }
        let note = { (gain: Gain, isMore: Bool, short: String) in
            StandingNote(
                text: gain.text(locale: locale) + (isMore ? " over" : " \(short)"),
                against: isMore ? .more : .less,
            )
        }
        let weights = gains.compactMap { gain, isMore in
            if case let .weight(weight) = gain { (weight: weight, isMore: isMore) } else { nil }
        }
        // Of two as far, the one short of the plan.
        if let farthest = weights.max(by: {
            ($0.weight.kilograms, $0.isMore ? 0 : 1) < ($1.weight.kilograms, $1.isMore ? 0 : 1)
        }) {
            return note(.weight(farthest.weight), farthest.isMore, "under")
        }
        guard let total = Gain.total(gains) else { return nil }
        return note(total.gain, total.isMore, "short")
    }

    /// What its plan asked for, where it was done at other numbers, and how it stands against the
    /// last time: "Planned 45 lb. 10 lb more than last time." `plannedSets` is how many the plan
    /// asked for where fewer were done. Nil with nothing to say.
    public func reviewText(
        change: Change?,
        plannedSets: Int? = nil,
        locale: Locale = .current,
    ) -> ReviewText? {
        let offPlan = offPlan(locale: locale)
        let sets = plannedSets.map { counted($0, "set", "sets", locale: locale) }
        let planned = [sets?.replacing(" ", with: noBreakSpace)].compactMap(\.self)
            + (offPlan?.parts ?? [])
        let texts = [
            planned.isEmpty ? nil : "Planned " + planned.joined(separator: " · "),
            change?.sentence(locale: locale),
        ].compactMap(\.self)
        let spoken = [
            sets.map { "Planned \($0)" },
            offPlan?.spoken,
            change?.spokenText(locale: locale),
        ].compactMap(\.self)
        guard !texts.isEmpty else { return nil }
        return ReviewText(
            text: texts.map { $0 + "." }.joined(separator: " "),
            spoken: spoken.joined(separator: ". "),
        )
    }
}

extension FinishedWorkout {
    /// How many sets the plan asked for of `exercise`, where fewer were done; else nil.
    public func setsPlanned(of exercise: LoggedExercise) -> Int? {
        let planned = workout.exercises.filter { $0.exercise.id == exercise.id }
            .map(\.plan.sets).reduce(0, +)
        return planned > exercise.rounds.count ? planned : nil
    }

    /// How `exercise` went against its plan (`LoggedExercise.planNote(locale:)`), or with its
    /// sets at their numbers but fewer than planned, "1 set short".
    public func planNote(
        of exercise: LoggedExercise,
        locale: Locale = .current,
    ) -> StandingNote? {
        exercise.planNote(locale: locale) ?? setsPlanned(of: exercise).map { planned in
            let missing = counted(planned - exercise.rounds.count, "set", "sets", locale: locale)
            return StandingNote(
                text: missing.replacing(" ", with: noBreakSpace) + " short",
                against: .less,
            )
        }
    }
}

extension Gain {
    /// `gains` but for weights, together, less those that went the other way; nil where they even
    /// out. In more than one measure, as from an exercise customized midway, reps go first.
    fileprivate static func total(
        _ gains: [(gain: Gain, isMore: Bool)],
    ) -> (gain: Gain, isMore: Bool)? {
        let signed = { (amount: Double, isMore: Bool) in isMore ? amount : -amount }
        var (reps, seconds, distance) = (0.0, 0.0, 0.0)
        var unit: DistanceUnit?
        for (gain, isMore) in gains {
            switch gain {
            case .weight: continue
            case let .reps(amount): reps += signed(Double(amount), isMore)
            case let .seconds(amount): seconds += signed(Double(amount), isMore)
            case let .distance(amount):
                unit = unit ?? amount.unit
                distance += signed(amount.amount, isMore)
            }
        }
        if reps != 0 {
            return (.reps(Int(abs(reps))), reps > 0)
        }
        if seconds != 0 {
            return (.seconds(Int(abs(seconds))), seconds > 0)
        }
        let gone = abs(distance).toHundredths
        return unit.flatMap { gone > 0 ? (.distance(Distance(gone, $0)), distance > 0) : nil }
    }
}
