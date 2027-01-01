import Foundation

// A superset's own rest, after each round, the last included, which is the way to the next
// exercise. Going from one member to the next takes no time. Every member holds the same value, as
// they hold one round count: Auto, derived from the members' own rests, until a step or the Auto
// switch sets it by hand.

extension Rest {
    /// This one, or, while it is Auto, the first of `others` set by hand, so a value set on any
    /// member of rows that join wins over an automatic one; a value kept for later is taken from
    /// the first that has one.
    func filled(from others: [Rest]) -> Rest {
        guard case let .auto(kept) = self else { return self }
        return others.first { !$0.isAuto }
            ?? .auto(kept: kept ?? others.lazy.compactMap(\.lastByHand).first)
    }
}

extension Workout {
    /// The parts `id`'s sheet steps, in order: a plain row's plan, a ride's heart rate, then its
    /// rest; a superset member's the same, but its superset's rest after each round, its own rest
    /// kept, unread, for when it leaves. Every row has a rest, a one-set row's and a one-round
    /// superset's too.
    public func sheetParts(of id: WorkoutExercise.ID) -> [SheetPart] {
        guard let row = exercises.first(where: { $0.id == id }) else { return [] }
        let plan = row.exercise.planParts.map(SheetPart.plan)
        let heartRate: [SheetPart] = row.plan.heartRateTarget == nil ? [] : [.heartRate]
        return plan + heartRate + [row.supersetID == nil ? .plan(.rest) : .restAfterRound]
    }

    /// A superset's rest for `id`'s superset, in seconds: the value set on its members, else the
    /// rest after a round derived from the members. Nil for a plain row.
    public func restAfterRound(of id: WorkoutExercise.ID) -> Int? {
        guard let row = exercises.first(where: { $0.id == id }), row.supersetID != nil
        else { return nil }
        return row.roundRest.seconds(derived: derivedRestAfterRound(of: id))
    }

    /// The rest in words, for VoiceOver.
    public func spokenRestAfterRound(of id: WorkoutExercise.ID, locale: Locale = .current)
        -> String
    {
        restAfterRound(of: id).map { WorkoutExercise.spokenRest($0, locale: locale) } ?? ""
    }

    public func canStepRestAfterRound(
        of id: WorkoutExercise.ID,
        by direction: StepDirection,
    ) -> Bool {
        restAfterRound(of: id)?.steppedRest(by: direction) != nil
    }

    /// Moves a superset's rest a step, from what it reads now, and sets it by hand.
    public mutating func stepRestAfterRound(
        of id: WorkoutExercise.ID,
        by direction: StepDirection,
    ) {
        guard let value = restAfterRound(of: id)?.steppedRest(by: direction) else { return }
        setRestAfterRound(value, of: id)
    }

    /// Sets a superset's rest by hand, as a step does.
    public mutating func setRestAfterRound(_ seconds: Int, of id: WorkoutExercise.ID) {
        setRoundRest(.byHand(seconds: WorkoutExercise.heldRest(seconds)), of: id)
    }

    /// Whether `id`'s superset derives its rest from its members; false for a plain row.
    public func isRoundAuto(of id: WorkoutExercise.ID) -> Bool {
        guard let row = exercises.first(where: { $0.id == id }), row.supersetID != nil
        else { return false }
        return row.roundRest.isAuto
    }

    /// Makes `id`'s superset derive its rest from its members (on), keeping the rest set by
    /// hand for later, or brings that back (off), or, if there is none, keeps the rest it reads
    /// now.
    public mutating func setRoundAuto(_ isAuto: Bool, of id: WorkoutExercise.ID) {
        guard let row = exercises.first(where: { $0.id == id }), row.supersetID != nil
        else { return }
        setRoundRest(
            row.roundRest.settingAuto(isAuto, derived: derivedRestAfterRound(of: id)),
            of: id,
        )
    }

    /// Gives `id`'s superset `rest`, keeping its round count; nothing for a plain row.
    private mutating func setRoundRest(_ rest: Rest, of id: WorkoutExercise.ID) {
        guard let index = exercises.firstIndex(where: { $0.id == id }),
              let superset = exercises[index].supersetID, let run = supersetRun(at: index)
        else { return }
        exercises.formSuperset(
            superset,
            at: run,
            rounds: exercises[run.lowerBound].plan.sets,
            rest: rest,
        )
    }

    /// The rest after a round when none is set: the longest of the members' own rests, less a
    /// minute for what the others gave its muscles to recover, never under 30 s, or the whole of
    /// it when two members load the same muscle (`Exercise.loadsSameMuscle(as:)`); never more than
    /// the longest, so a superset of stretches rests none.
    private func derivedRestAfterRound(of id: WorkoutExercise.ID) -> Int {
        guard let row = exercises.first(where: { $0.id == id }) else { return 0 }
        let rows = [row] + partners(of: id)
        let longest = rows.map(\.rest).max() ?? 0
        let members = rows.map(\.exercise)
        let sharesMuscle = members.indices.contains { first in
            members.indices.contains { second in
                first < second && members[first].loadsSameMuscle(as: members[second])
            }
        }
        return sharesMuscle ? longest : min(longest, max(longest - 60, 30))
    }
}

extension Exercise {
    /// Whether both work one muscle hard enough that neither rests it for the other: by the
    /// muscles each mostly works, or, where either has none known (one someone created), by
    /// muscle group. Work for the chest loads the front of the shoulders too, about as hard as
    /// the chest in a push-up (59% and 64% of maximum, Snarr and Esco 2013,
    /// https://doi.org/10.2478/hukin-2013-0070).
    fileprivate func loadsSameMuscle(as other: Exercise) -> Bool {
        if worksChest && other.worksFrontDelts || worksFrontDelts && other.worksChest {
            return true
        }
        guard !tags.primary.isEmpty, !other.tags.primary.isEmpty else {
            return !muscleGroups.isDisjoint(with: other.muscleGroups)
        }
        return !tags.primary.isDisjoint(with: other.tags.primary)
    }

    /// Work, not a stretch, mostly for the chest, or for it at all where only groups are known.
    private var worksChest: Bool {
        guard !isStretch else { return false }
        return tags.primary.contains(.chest)
            || tags.primary.isEmpty && muscleGroups.contains(.chest)
    }

    /// Work, not a stretch, mostly for the front of the shoulders, or for the shoulders at all
    /// where only groups are known: a pull for their back rests while the chest works.
    private var worksFrontDelts: Bool {
        guard !isStretch else { return false }
        return tags.primary.contains(.frontDelts)
            || tags.primary.isEmpty && muscleGroups.contains(.shoulders)
    }
}
