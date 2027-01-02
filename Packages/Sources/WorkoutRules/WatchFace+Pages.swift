import Foundation

/// The Watch's left page: the workout's name, its time, and how far through it is.
public struct WatchTimePage: Equatable, Sendable {
    public var name: String
    public var time: String
    /// The share of the workout's sets done, which its one bar fills by.
    public var doneShare: Double
    /// Under the bar: "4 of 9 sets".
    public var count: String
    /// The bar and its count, to VoiceOver: "4 of 9 sets done".
    public var progress: String
    public var isPaused: Bool
    /// Whether End offers Finish: only once a set is logged (`WorkoutSession.offersFinish`).
    public var offersFinish: Bool
}

/// One row of the Watch's right page: the whole workout.
public struct WatchListRow: Equatable, Sendable, Identifiable {
    public enum Dot: Equatable, Sendable {
        case done
        case current
        case toDo
    }

    public var id: WorkoutExercise.ID
    public var name: String
    /// "3 × 12 done", "2 of 3", "3 × 10 × 25 lb".
    public var detail: String
    /// The detail as VoiceOver hears it: "Set 2 of 3" for "2 of 3", else as it shows.
    public var spokenDetail: String
    public var dot: Dot
    /// The name of the section it is first in; empty for one without a name, nil for a row not
    /// first in one.
    public var opens: String?
}

extension LiveWorkout {
    /// The left page at `now`.
    public func watchTimePage(at now: Date, locale: Locale = .current) -> WatchTimePage {
        let (doneCount, totalCount) = setsTally
        return WatchTimePage(
            name: workoutName,
            time: WorkoutSession.elapsedText(workoutSession.elapsed(at: now), locale: locale),
            doneShare: totalCount > 0 ? Double(doneCount) / Double(totalCount) : 0,
            count: setsText(locale: locale),
            progress: spokenProgress(done: doneCount, total: totalCount, locale: locale),
            isPaused: workoutSession.isPaused,
            offersFinish: workoutSession.offersFinish,
        )
    }

    /// The right page's rows, the current one's detail as the set page's caption reads, "2 of 3",
    /// an exercise swapped partway in two, as on the phone (`WorkoutParts`), and each section's
    /// first row with its name. An empty section has no row, and so doesn't show.
    public func watchList(locale: Locale = .current) -> [WatchListRow] {
        let shown = parts.shown
        var rows = shown.listRows(locale: locale)
        for index in rows.indices {
            rows[index].opens = shown.workout.sectionOpened(by: rows[index].id)?.name
        }
        return rows
    }

    private func listRows(locale: Locale) -> [WatchListRow] {
        let finished = finishedRows
        let current = currentSet
        return workout.exercises.map { row in
            let plan = row.compactPlan(locale: locale)
            if finished.contains(row.id) {
                let detail = plan + " " + String(localized: "done")
                return WatchListRow(
                    id: row.id,
                    name: row.exercise.name,
                    detail: detail,
                    spokenDetail: detail,
                    dot: .done,
                )
            }
            if let current, current.row == row.id {
                let word = WorkoutExercise.progressWord(inRounds: goesInRounds(row.id))
                let round = current.round.localized(locale)
                let place = "\(round) of \(row.plan.sets.localized(locale))"
                return WatchListRow(
                    id: row.id,
                    name: row.exercise.name,
                    detail: place,
                    spokenDetail: "\(word) \(place)",
                    dot: .current,
                )
            }
            return WatchListRow(
                id: row.id,
                name: row.exercise.name,
                detail: plan,
                spokenDetail: plan,
                dot: .toDo,
            )
        }
    }

    /// The name the workout session keeps, else the workout's.
    var workoutName: String {
        workoutSession.workoutName.isEmpty ? workout.name : workoutSession.workoutName
    }
}

extension WorkoutExercise {
    /// The plan in one short line for the Watch's list and its rest before an exercise, its
    /// values as its sheet reads them (`value(of:locale:)`) joined by "×", but for one side
    /// "/side", as a pair's weight reads, not the sheet's "per side": "3 × 12",
    /// "3 × 10/side × 25 lb", "3 × 1m"; where its sets differ, their range, since the line is
    /// short however few they are: "3 × 8–12 × 30–40 lb".
    func compactPlan(locale: Locale) -> String {
        compactParts(locale: locale).joined(separator: Self.compactJoin)
    }

    static let compactJoin = "\(noBreakSpace)× "

    /// `compactPlan`'s values, the weight last where the exercise holds one.
    func compactParts(locale: Locale) -> [String] {
        var parts: [PlanPart] = [.sets, .target]
        if shownWeight != nil {
            parts.append(.weight)
        }
        let first = at(round: 1)
        return parts.map { part in
            let range = variedText(of: part, isRange: true, locale: locale)
            guard part == .target, exercise.isPerSide else {
                return range.map { qualified($0, part) } ?? first.value(of: part, locale: locale)
            }
            return (range ?? first.plan.target.number(locale: locale)) + wholeSide
        }
    }
}

extension LinkEnd {
    /// The finished page's line: "9 sets in 24:10".
    public func summary(locale: Locale = .current) -> String {
        let time = WorkoutSession.elapsedText(.seconds(elapsed), locale: locale)
        let count = sets.localized(locale)
        return sets == 1 ? String(localized: "1 set in \(time)")
            : String(localized: "\(count) sets in \(time)")
    }
}
