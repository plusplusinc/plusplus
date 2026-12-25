import Foundation

/// Reads a plan someone pasted, from a chat, a coach, a note, or a spreadsheet, into workouts.
/// Rules only, with no network and no model, so the same words always read the same.
///
/// It never guesses quietly: a row says what was decided for it (`PastedRow.notices`), and a line
/// that gave nothing is in `PastedPlan.leftOut`. Nothing is saved here.
public struct PlanReader {
    private let names: ExerciseNames
    private let appUnit: WeightUnit

    private var workouts: [DraftWorkout] = []
    private var leftOut: [LeftOutLine] = []
    /// Under a heading such as "Tips", where nothing is an exercise.
    private var isTalk = false
    /// The superset or circuit whose heading was read last.
    private var circuit: Circuit?
    private var supersetCount = 0
    /// Where the lines since the last empty one start, in the last workout's rows.
    private var blockStart = 0

    private struct DraftWorkout {
        var name = ""
        var rows: [RowDraft] = []
        /// For a row with none of its own.
        var rest: Int?
    }

    private struct Circuit {
        let id: String
        var rounds: Int?
        var rest: Int?
        var hasRows = false
    }

    /// `exercises` are the ones there are to find, and `unit` is for weights that name none.
    public init(exercises: ExerciseList = .builtIn, unit: WeightUnit) {
        names = ExerciseNames(exercises.all)
        appUnit = unit
    }

    public func plan(from text: String) -> PastedPlan {
        var reader = self
        for line in reader.withNeighbors(PlanLine.lines(of: text)) {
            reader.read(line)
        }
        return reader.finished()
    }

    /// Marks the lines their neighbors show to be exercises: a name with its sets on the line
    /// after, and a name in a list where most are exercises it knows.
    private func withNeighbors(_ lines: [PlanLine]) -> [PlanLine] {
        let readings = lines.map { LineReading(PlanWords.withDigits($0.text)) }
        var lines = lines
        for index in lines.indices.dropLast() {
            let next = readings[index + 1]
            lines[index].isBeforeNumbers = !readings[index].hasNumbers && next.hasScheme
                && !next.name.contains(where: \.isLetter)
        }
        let starts = lines.indices.filter { $0 == 0 || lines[$0].startsBlock }
        for (start, end) in zip(starts, starts.dropFirst() + [lines.count]) {
            let whole = start ..< end
            let isKnown = whole.filter { names.match(readings[$0].name) != nil }
            guard isKnown.count > 2, isKnown.count * 2 >= whole.count else { continue }
            for index in whole {
                lines[index].isInList = index != whole.lowerBound || lines[index].isBulleted
            }
        }
        return lines
    }

    // MARK: A line at a time

    private mutating func read(_ line: PlanLine) {
        if line.startsBlock {
            blockStart = workouts.last?.rows.count ?? 0
            if circuit?.hasRows == true { circuit = nil }
        }
        if let day = line.workout, day != workouts.last?.name {
            open(day)
        }
        var text = PlanWords.withDigits(line.text)
        if let day = PlanWords.dayAndExercises(text) {
            open(day.day)
            text = day.rest
        }
        if readInlineCircuit(text, line) { return }
        var line = line
        if let after = PlanWords.withoutLabel(text, names) {
            text = after
            line.isInList = true
        }
        if readUnsupported(text, line) || readCircuit(text, line) || readHeading(text, line)
            || readRest(text)
        {
            return
        }
        if isTalk, !line.isBulleted || !isPlainlyExercise(text) {
            return leaveOut(line, .talk)
        }
        let pieces = PlanWords.pieces(of: text)
        for (index, piece) in pieces.enumerated() where !readExercise(piece, line, index) {
            leaveOut(line, LineReading(piece.text).hasNumbers ? .unread : .talk)
        }
    }

    private mutating func leaveOut(_ line: PlanLine, _ reason: LeftOutLine.Reason) {
        guard leftOut.last?.line != line.number else { return }
        leftOut.append(LeftOutLine(line: line.number, text: line.original, reason: reason))
    }

    private mutating func open(_ name: String) {
        if workouts.last?.rows.isEmpty == true {
            workouts.removeLast()
        }
        workouts.append(DraftWorkout(name: name))
        isTalk = false
        circuit = nil
        blockStart = 0
    }

    private mutating func append(_ row: RowDraft) {
        if workouts.isEmpty { workouts.append(DraftWorkout()) }
        workouts[workouts.count - 1].rows.append(row)
    }

    private var lastRow: RowDraft? {
        workouts.last?.rows.last
    }

    private mutating func changeLastRow(_ change: (inout RowDraft) -> Void) {
        guard let workout = workouts.indices.last,
              let row = workouts[workout].rows.indices.last else { return }
        change(&workouts[workout].rows[row])
    }

    // MARK: Lines that aren't exercises

    private mutating func readUnsupported(_ text: String, _ line: PlanLine) -> Bool {
        guard PlanWords.isUnsupported(text) else { return false }
        leaveOut(line, .unsupported)
        return true
    }

    /// "Superset 1 (3 rounds):", "3 rounds, rest 60 sec", "Circuit x 4": the rows under it are one
    /// superset.
    private mutating func readCircuit(_ text: String, _ line: PlanLine) -> Bool {
        guard let heading = PlanWords.circuit(text) else { return false }
        supersetCount += 1
        if let name = heading.name { open(name) }
        circuit = Circuit(id: "s\(supersetCount)", rounds: heading.rounds, rest: heading.rest)
        isTalk = false
        return true
    }

    private mutating func readInlineCircuit(_ text: String, _ line: PlanLine) -> Bool {
        guard let whole = PlanWords.inlineCircuit(text) else { return false }
        _ = readCircuit(whole.heading, line)
        for (index, exercise) in whole.exercises.enumerated()
            where !readExercise(.init(text: exercise), line, index)
        {
            leaveOut(line, .unread)
        }
        _ = readRest(whole.after)
        circuit = nil
        return true
    }

    private mutating func readHeading(_ text: String, _ line: PlanLine) -> Bool {
        let reading = LineReading(text)
        switch PlanWords.heading(text, line, reading, names) {
        case let .workout(name):
            open(name)
            // "Full body, rest 90 sec between sets".
            workouts[workouts.count - 1].rest = reading.rest
        case .section:
            isTalk = false
            circuit = nil
            return true
        case .talk:
            isTalk = true
            leaveOut(line, .talk)
        case .restDay, .date:
            leaveOut(line, .talk)
        case nil:
            return false
        }
        return true
    }

    /// A line that is only a rest: the superset's it follows, or every row's that has none.
    private mutating func readRest(_ text: String) -> Bool {
        let reading = LineReading(text)
        guard let rest = reading.rest, !reading.hasNumbers, PlanWords.isOnlyRest(reading.name)
        else { return false }
        guard let workout = workouts.indices.last, !workouts[workout].rows.isEmpty else {
            if workouts.isEmpty { workouts.append(DraftWorkout()) }
            workouts[workouts.count - 1].rest = rest
            return true
        }
        let rows = workouts[workout].rows
        if blockStart >= rows.count {
            workouts[workout].rest = rest
        } else if let superset = rows.last?.superset {
            for row in rows.indices where rows[row].superset == superset {
                workouts[workout].rows[row].rest = rest
            }
        } else {
            for row in rows.indices.dropFirst(blockStart) where rows[row].rest == nil {
                workouts[workout].rows[row].rest = rest
            }
        }
        return true
    }

    // MARK: Exercises

    /// Whether a line among tips is an exercise after all: a name it knows and its sets, no more.
    private func isPlainlyExercise(_ text: String) -> Bool {
        let reading = LineReading(text)
        return reading.hasScheme && reading.sets != nil && reading.words.isEmpty
            && names.match(reading.name) != nil
    }

    private mutating func readExercise(
        _ piece: PlanWords.Piece,
        _ line: PlanLine,
        _ index: Int,
    ) -> Bool {
        var reading = LineReading(piece.text)
        if readMore(&reading, piece, line) { return true }
        guard reading.name.contains(where: \.isLetter) else { return false }
        let match = reading.settleName(names, in: piece.text)
        let isSaid = reading.hasNumbers
        let isPlaced = isSaid || line.isHeading || line.isBeforeNumbers || line.isInList
        guard match != nil || isPlaced && PlanWords.couldBeName(reading.name)
        else { return false }
        if !isSaid, match != nil, circuit == nil, !PlanWords.isOnlyName(piece.text, reading) { return false }
        var draft = RowDraft(line: line.number, text: line.original, reading: reading, match: match)
        draft.rest = reading.rest
        draft.reading.words += line.asides
        if piece.isGuessedTogether { draft.notices.append(.takenAsSuperset) }
        if circuit != nil {
            circuit?.hasRows = true
            draft.superset = circuit?.id
            draft.reading.sets = draft.reading.sets ?? circuit?.rounds
            draft.rest = draft.rest ?? circuit?.rest
        } else if let group = piece.group {
            draft.superset = "\(max(workouts.count, 1))\(group)"
        }
        if piece.joins, let last = lastRow {
            if last.superset == nil {
                supersetCount += 1
                let id = "s\(supersetCount)"
                changeLastRow { $0.superset = id }
            }
            draft.superset = lastRow?.superset
        }
        append(draft)
        return true
    }

    /// A line under an exercise that says how much of it, or gives one more set.
    private mutating func readMore(
        _ reading: inout LineReading,
        _ piece: PlanWords.Piece,
        _ line: PlanLine,
    ) -> Bool {
        // A page copied whole has an empty line between a name and its sets.
        guard let last = lastRow,
              blockStart < (workouts.last?.rows.count ?? 0) || !last.reading.hasNumbers
        else { return false }
        if piece.isSet {
            changeLastRow { row in
                if !reading.isSetBySet {
                    reading.isSetBySet = true
                    reading.settleSet()
                }
                row.add(reading)
            }
            return true
        }
        let isNameless = !reading.name.contains(where: \.isLetter)
        guard isNameless else { return false }
        if reading.hasNumbers, last.isOpen || !reading.hasScheme {
            if let leading = reading.leading, reading.amounts.isEmpty {
                reading.amounts = [.reps(leading)]
                reading.leading = nil
                if last.reading.sets == nil { reading.isSetBySet = true }
            }
            changeLastRow { $0.add(reading) }
            return true
        }
        if reading.rest != nil || !reading.words.isEmpty, !reading.hasNumbers {
            changeLastRow { $0.add(reading) }
            return true
        }
        return false
    }

    // MARK: The whole plan

    private func finished() -> PastedPlan {
        // One weight that names its unit speaks for those that don't.
        let units = workouts.flatMap(\.rows).compactMap(\.reading.unit)
        let unit = units.first ?? appUnit
        var isAssumed = false
        let read = workouts.filter { !$0.rows.isEmpty }.map { draft in
            var rows = draft.rows.map { row in
                var row = row
                row.rest = row.rest ?? (row.superset == nil ? draft.rest : nil)
                var builder = RowBuilder(row, names: names, unit: unit)
                let built = builder.row()
                isAssumed = isAssumed || builder.usesAssumedUnit
                return built
            }
            Self.formSupersets(draft, &rows)
            return PastedWorkout(name: draft.name, rows: rows)
        }
        return PastedPlan(
            workouts: read,
            leftOut: leftOut,
            assumedUnit: isAssumed && units.isEmpty ? unit : nil,
        )
    }

    /// Joins the rows drafted as supersets, by the rules the app holds them to: next to each
    /// other, one round count, one rest.
    private static func formSupersets(_ draft: DraftWorkout, _ rows: inout [PastedRow]) {
        var start = 0
        while start < rows.count {
            var end = start + 1
            let id = draft.rows[start].superset
            while id != nil, end < rows.count, draft.rows[end].superset == id {
                end += 1
            }
            if end - start > 1 {
                join(Array(start ..< end), draft, &rows)
            } else if let rest = draft.rest, draft.rows[start].rest == nil {
                rows[start].row.plan.rest = .byHand(seconds: rest)
            }
            start = end
        }
    }

    private static func join(_ run: [Int], _ draft: DraftWorkout, _ rows: inout [PastedRow]) {
        let written = run.filter { draft.rows[$0].reading.sets != nil }
        let rounds = rows[written.first ?? run[0]].row.plan.sets
        for row in run where rows[row].row.plan.sets != rounds {
            if written.contains(row) {
                rows[row].notices.append(.sharedSets(said: rows[row].row.plan.sets))
            }
        }
        for row in run where draft.rows[row].reading.sets == nil {
            rows[row].notices.removeAll { $0 == .oneSet }
        }
        let rest = run.reversed().lazy.compactMap { draft.rows[$0].rest }.first ?? draft.rest
        var exercises = rows.map(\.row)
        exercises.formSuperset(
            UUID(),
            at: run,
            rounds: rounds,
            rest: rest.map { .byHand(seconds: $0.clamped(to: PlanLimits.rest)) } ?? .neverSet,
        )
        for row in run {
            // The rest is the superset's; each row's own goes back to following its target.
            exercises[row].plan.rest = .neverSet
            rows[row].row = exercises[row]
        }
    }
}
