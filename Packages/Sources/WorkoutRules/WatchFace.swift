import Foundation

/// What the Watch's set page shows at a moment, as plain values, so its views hold no rules: the
/// exercise's name and dot, its set bars, the caption under them, the big middle, and the key.
/// Read from `LiveWorkout.situation(at:)`, at the moment, so a view that reads it once a second
/// counts down with no tick stored.
public struct WatchFace: Equatable, Sendable {
    /// The dot before the name: green while a set is up, purple once the last is logged, gray
    /// while paused and through the rest before the exercise.
    public enum Dot: Equatable, Sendable {
        case active
        case done
        case quiet
    }

    /// One bar, as the Live Activity draws it too.
    public typealias Bar = WorkoutActivityState.Bar

    /// The big middle of the page.
    public enum Middle: Equatable, Sendable {
        /// The set's numbers, each over what it counts: "5" "reps", "45" "lb".
        case figures([PlanFigure])
        /// A count with its label over it: "Start in" "0:05", "Rest" "0:28".
        case count(label: String, time: String)
        /// A timed set's own count, "0:42", with no "of 1:00" under it: the bar and the key's
        /// fill already say how far it has run.
        case timed(time: String)
        /// Every set logged: "9 of 9" over "sets done in 24:10".
        case allLogged(count: String, detail: String)
    }

    /// The key at the bottom; nil through "Start in", which takes no log (as on the phone).
    public enum Key: Equatable, Sendable {
        /// Logs the set, saying what it logs: "Log set", "Log left".
        case log(String)
        /// Skip and +15, with the share of the rest run, which fills Skip.
        case rest(fill: Double)
        /// Logs a timed set before its count ends, with the share run, which fills it.
        case logEarly(fill: Double)
        case finish
        /// Resumes a paused workout: "Continue", as the phone's key says.
        case resume
    }

    /// Which way along the workout the page goes between two exercises: down to a later one, or
    /// back up a superset's loop to its first member, at a round's end.
    public enum Way: Equatable, Sendable {
        case down
        case loop
    }

    /// The exercise the page is on, which its header stays with.
    public var exercise: WorkoutExercise.ID
    /// The way it came from the exercise before it in the workout's order, and the way it goes
    /// to the one after.
    public var cameBy: Way
    public var leavesBy: Way
    public var name: String
    public var dot: Dot
    /// The exercise's sets in order, each one bar, or a pair of bars for one done a side at a
    /// time.
    public var bars: [[Bar]]
    public var captionRuns: [CaptionRun]
    public var middle: Middle
    public var key: Key?
    /// Paused: the middle reads quieter.
    public var isQuiet: Bool
    /// The whole seconds a count in the middle shows, which its digits roll by: down as each
    /// goes, up on +15.
    public var countLeft: Double?
    /// Through a rest before another exercise, the page is that exercise's, ahead of it: "next"
    /// over its name, its dot gray.
    public var isNext = false
    /// The section the page's exercise starts, while its name may show over the exercise's.
    public var opening: Opening?
    /// A set's figures in words, one for each, as the phone's current exercise reads them, for
    /// VoiceOver: "10 reps per side", "50 pounds". Empty with no figures in the middle.
    public var spokenFigures: [String] = []
    /// The set whose figures show, and what each figure is: the part a tap on it takes for the
    /// crown to change (`LiveWorkout.turning(_:of:by:)`). No parts where the phone's sheet for
    /// the set steps none.
    public var set: PlannedSet?
    public var turns: [PlanPart] = []
    /// What each of `turns` is called, for VoiceOver: "Reps", "Distance", "Weight".
    public var turnNames: [String] = []
    /// The set's figures as its plan has them, the same whatever it is changed to.
    public var plannedFigures: [PlanFigure] = []

    /// The face with a count of `left` seconds in its middle, shown in whole seconds rounded
    /// up, as its time reads.
    func counting(_ left: Double) -> Self {
        var face = self
        face.countLeft = max(0, left).rounded(.up)
        return face
    }
}

extension LiveWorkout {
    /// The set page at `now`; nil with no workout in progress or nothing in it to do. It reads as
    /// the phone does, an exercise swapped partway in two (`WorkoutParts`), and its `set`, which
    /// the crown changes, is the workout's own.
    public func watchFace(at now: Date, locale: Locale = .current) -> WatchFace? {
        let parts = parts
        guard var face = parts.shown.unpausedFace(at: now, locale: locale) else { return nil }
        face.set = face.set.map(parts.planned)
        face.opening = parts.shown.opening(on: face.exercise, at: now)
        if workoutSession.isPaused {
            // No "Paused" in the caption: the gray dot, the quiet middle, and Continue say it,
            // and on a two-line name the longer caption pushed the count onto the key.
            face.dot = .quiet
            for index in face.captionRuns.indices {
                face.captionRuns[index].bar = nil
            }
            face.key = .resume
            face.isQuiet = true
        }
        return face
    }

    private func unpausedFace(at now: Date, locale: Locale) -> WatchFace? {
        let clock = workoutSession.clock(at: now)
        switch situation(at: now) {
        case .notStarted, .nothingToDo:
            return nil
        case let .comingUp(set):
            let left = Double(startIn(before: set))
            return startInFace(set, left: left, locale: locale)
        case let .countingIn(count):
            let left = count.startClock - clock - Self.startInHold
            return startInFace(count.set, left: left, locale: locale)
        case let .doing(set, timed?):
            let left = timed.remaining(atClock: clock)
            let length = Double(timed.length)
            let middle = WatchFace.Middle.timed(time: Self.countText(left, locale: locale))
            let key = WatchFace.Key.logEarly(fill: Self.share(run: length - left, of: length))
            return setFace(set, locale: locale, middle: middle, key: key).counting(left)
        case let .doing(set, nil):
            let item = row(of: set)?.at(set, in: self)
            let figures = item?.shownFigures(side: set.side, locale: locale) ?? []
            let key = logText.map { WatchFace.Key.log($0) }
            var face = setFace(set, locale: locale, middle: .figures(figures), key: key)
            face.spokenFigures = item?.spokenFigureParts(side: set.side, locale: locale) ?? []
            face.set = set
            face.turns = sheetParts(of: set)
            face.turnNames = face.turns.compactMap { item?.label(of: $0) }
            face.plannedFigures = row(of: set)?.at(round: set.round)
                .shownFigures(side: set.side, locale: locale) ?? []
            return face
        case let .resting(rest):
            let left = rest.shownLeft(atClock: clock)
            let time = Self.countText(left, locale: locale)
            let run = (rest.skippedAt ?? clock) - rest.startClock
            let key = WatchFace.Key.rest(fill: Self.share(run: run, of: Double(rest.length)))
            let middle = WatchFace.Middle.count(label: String(localized: "Rest"), time: time)
            // Between two exercises the page leaves the one finished at the log, as the phone's
            // current exercise does, and rests on the next.
            let face = rest.leadsToAnotherExercise
                ? nextFace(rest.next, locale: locale, middle: middle, key: key)
                : doneFace(after: rest.after, locale: locale, middle: middle, key: key)
            return face.counting(left)
        case .allLogged:
            return allLoggedFace(at: now, locale: locale)
        }
    }

    /// The page through "Start in", `set` up. As the workout comes to another exercise, its first
    /// included, the caption ends with the weight to fetch: "1 of 3  Left, 30 lb". Before
    /// another set or side of the exercise just done, the weight is in hand.
    private func startInFace(_ set: PlannedSet, left: Double, locale: Locale) -> WatchFace {
        let middle = WatchFace.Middle.count(
            label: String(localized: "Start in"),
            time: Self.countText(left, locale: locale),
        )
        let isAnother = workoutSession.sets.last?.planned.row != set.row
        let weight = isAnother ? weight(for: set, locale: locale) : nil
        return setFace(set, locale: locale, middle: middle, key: nil, fetching: weight)
            .counting(left)
    }

    /// The weight `set` takes, the set's own where its exercise's sets differ: "30 lb/side"; nil
    /// for an exercise that holds none.
    private func weight(for set: PlannedSet, locale: Locale) -> WatchFace.CaptionRun? {
        guard let row = row(of: set), row.shownWeight != nil else { return nil }
        var run = WatchFace.CaptionRun(row.at(set, in: self).value(of: .weight, locale: locale))
        run.isWeight = true
        return run
    }

    /// After the last set: "9 of 9" "sets done in 24:10", and Finish.
    private func allLoggedFace(at now: Date, locale: Locale) -> WatchFace? {
        guard let last = finishingSet else { return nil }
        let (done, total) = setsTally
        let elapsed = WorkoutSession.elapsedText(workoutSession.elapsed(at: now), locale: locale)
        let middle = WatchFace.Middle.allLogged(
            count: String(localized: "\(done) of \(total)"),
            detail: String(localized: "sets done in \(elapsed)"),
        )
        return doneFace(after: last, locale: locale, middle: middle, key: .finish)
    }

    /// The page with `set` up: its bars green at it, its caption "2 of 3  Left", then `weight`,
    /// which the side makes room for first, then the place.
    private func setFace(
        _ set: PlannedSet,
        locale: Locale,
        middle: WatchFace.Middle,
        key: WatchFace.Key?,
        fetching weight: WatchFace.CaptionRun? = nil,
    ) -> WatchFace {
        var caption = place(of: set, as: .current, locale: locale)
            .map { $0.leaving(weight == nil ? .never : .second) }
        if let side = set.side {
            // "2 of 3" held together, so a caption that wraps breaks only after the gap.
            for index in caption.indices where !caption[index].isSpokenOnly {
                caption[index].text.replace(" ", with: noBreakSpace)
            }
            let leaving = weight == nil ? WatchFace.CaptionRun.Leaving.never : .first
            caption += [.gap.leaving(leaving), .init(side.text, .current, leaving: leaving)]
        }
        if let weight {
            caption += [.init(", ", leaving: .second), weight]
        }
        return WatchFace(
            exercise: set.row,
            cameBy: way(from: set, by: -1),
            leavesBy: way(from: set, by: 1),
            name: row(of: set)?.exercise.name ?? "",
            dot: .active,
            bars: bars(of: set.row, upTo: set),
            captionRuns: caption,
            middle: middle,
            key: key,
            isQuiet: false,
        )
    }

    /// The page through a rest before `next`, on another exercise, in or out of a superset:
    /// "next" over that exercise's name, its dot gray until its set is up and the dot turns
    /// green, its bars with none up yet, and its caption gray, the coming set's place and
    /// its plan: "2 of 2, 2 × 12", a comma since space alone ran the two numbers together, or
    /// the place alone where the two don't fit on one line, so the caption never takes a second
    /// line from the count. An exercise with a weight always shows it, white, to be fetched
    /// meanwhile: the plan goes first, then the place (`captionFits`). It is the coming set's,
    /// and the plan is left out where it says another, as one whose sets differ does. Nothing
    /// on it reads as a set done or up, so it is not taken for the rest after one.
    private func nextFace(
        _ next: PlannedSet,
        locale: Locale,
        middle: WatchFace.Middle,
        key: WatchFace.Key?,
    ) -> WatchFace {
        var face = setFace(next, locale: locale, middle: middle, key: key)
        face.isNext = true
        face.dot = .quiet
        face.bars = bars(of: next.row, upTo: nil)
        let place = place(of: next, as: nil, locale: locale)
        guard let weight = weight(for: next, locale: locale) else {
            let plan = row(of: next)?.compactPlan(locale: locale) ?? ""
            face.captionRuns = place + [.init(", " + plan, leaving: .first)]
            return face
        }
        var plan = row(of: next)?.compactParts(locale: locale) ?? []
        face.captionRuns = place.map { $0.leaving(.second) } + [.init(", ", leaving: .second)]
        if plan.popLast() == weight.text {
            let text = plan.map { $0 + WorkoutExercise.compactJoin }.joined()
            face.captionRuns.append(.init(text, leaving: .first))
        }
        face.captionRuns.append(weight)
        return face
    }

    /// The page just after `set` was logged: its bars purple through it, its caption
    /// "1 of 3 done".
    private func doneFace(
        after set: PlannedSet,
        locale: Locale,
        middle: WatchFace.Middle,
        key: WatchFace.Key?,
    ) -> WatchFace {
        let lastOfAll = currentSet == nil
        return WatchFace(
            exercise: set.row,
            cameBy: way(from: set, by: -1),
            leavesBy: way(from: set, by: 1),
            name: row(of: set)?.exercise.name ?? "",
            dot: lastOfAll ? .done : .active,
            bars: bars(of: set.row, upTo: nil),
            captionRuns: place(of: set, as: .done, locale: locale)
                + [.init(" " + String(localized: "done"))],
            middle: middle,
            key: key,
            isQuiet: false,
        )
    }

    /// "2 of 3", its number in `bar`'s color (gray with none), heard as "Set 2 of 3", or "Round
    /// 2 of 3" in a superset of more than one.
    private func place(
        of set: PlannedSet,
        as bar: WatchFace.Bar?,
        locale: Locale,
    ) -> [WatchFace.CaptionRun] {
        let word = WorkoutExercise.progressWord(inRounds: goesInRounds(set.row))
        let total = row(of: set)?.plan.sets ?? 0
        return [
            .init("\(word) ", spokenOnly: true),
            .init(set.round.localized(locale), bar),
            .init(" of " + total.localized(locale)),
        ]
    }

    /// The row's bars: each set's sides purple once logged, `current` green, the rest gray.
    func bars(of id: WorkoutExercise.ID, upTo current: PlannedSet?) -> [[WatchFace.Bar]] {
        guard let item = workout.exercises.first(where: { $0.id == id }) else { return [] }
        let done = done
        return item.rounds.map { round in
            item.sides.map { side in
                let set = PlannedSet(row: id, round: round, side: side)
                if set.isDone(in: done) {
                    return .done
                }
                return set == current ? .current : .toDo
            }
        }
    }

    /// The way between `set` and the set `step` from it, in the order logged and then the order
    /// left to do: back up a loop when the later of the two is on an exercise above the
    /// earlier's; down otherwise, and with no set there.
    private func way(from set: PlannedSet, by step: Int) -> WatchFace.Way {
        let ids = workout.exercises.map(\.id)
        let order = workoutSession.sets.map(\.planned).filter { ids.contains($0.row) }
            + setsLeft(notIn: done)
        guard let at = order.firstIndex(of: set), order.indices.contains(at + step),
              let here = ids.firstIndex(of: set.row),
              let there = ids.firstIndex(of: order[at + step].row)
        else { return .down }
        let (earlier, later) = step > 0 ? (here, there) : (there, here)
        return later < earlier ? .loop : .down
    }

    func row(of set: PlannedSet) -> WorkoutExercise? {
        workout.exercises.first { $0.id == set.row }
    }

    /// The set the Watch's finish page and the card's "Finish workout" are titled by after the
    /// last set: the one logged last whose exercise is still in the workout, so removing the
    /// exercise done last names the one done before it. Every set the plan holds is logged by
    /// then, so one is always found while the workout has a row.
    var finishingSet: PlannedSet? {
        workoutSession.sets.last(where: { row(of: $0.planned) != nil })?.planned
    }

    /// A count as it reads, whole seconds rounded up so 0:00 shows only at the end: "0:05".
    static func countText(_ seconds: Double, locale: Locale) -> String {
        Duration.seconds(max(0, seconds).rounded(.up))
            .formatted(.time(pattern: .minuteSecond).locale(locale))
    }

    private static func share(run: Double, of length: Double) -> Double {
        length > 0 ? min(1, max(0, run / length)) : 1
    }
}
