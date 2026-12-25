import Foundation

/// Reads a plan someone pasted, from a chat, a coach, a note, or a spreadsheet, into workouts.
/// Rules only, with no network and no model, so the same words always read the same.
///
/// It never guesses quietly: a row says what was decided for it (`PastedRow.notices`), and a line
/// that gave nothing is in `PastedPlan.leftOut`. Nothing is saved here.
public struct PlanReader {
    let names: ExerciseNames
    let appUnit: WeightUnit

    var workouts: [DraftWorkout] = []
    var leftOut: [LeftOutLine] = []
    /// Under a heading such as "Tips", where nothing is an exercise.
    var isTalk = false
    /// The superset or circuit whose heading was read last.
    var circuit: Circuit?
    var supersetCount = 0
    /// Where the lines since the last empty one start, in the last workout's rows.
    var blockStart = 0

    struct DraftWorkout {
        var name = ""
        var rows: [RowDraft] = []
        /// For a row with none of its own.
        var rest: Int?
    }

    struct Circuit {
        let id: String
        var rounds: Int?
        var rest: Int?
        var hasRows = false
    }

    /// `exercises` are the ones there are to find, and `unit` is for weights that name none.
    public init(exercises: ExerciseList = .builtIn, unit: WeightUnit) {
        self.init(finding: exercises.all, unit: unit)
    }

    init(finding exercises: [Exercise], unit: WeightUnit) {
        names = ExerciseNames(exercises)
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
    func withNeighbors(_ lines: [PlanLine]) -> [PlanLine] {
        let readings = lines.map { LineReading(PlanWords.withDigits($0.text)) }
        var lines = lines
        for index in lines.indices.dropLast() {
            let next = readings[index + 1]
            lines[index].isBeforeNumbers = !readings[index].hasNumbers && next.hasScheme
                && !next.name.contains(where: \.isLetter)
                && !PlanWords.isUnsupported(lines[index + 1].text)
                && PlanWords.isOnlyName(lines[index].text, readings[index])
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

    mutating func read(_ line: PlanLine) {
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
        var line = line
        if let after = PlanWords.withoutLabel(text, names) {
            text = after
            line.isInList = true
        }
        if readInlineCircuit(text, line) { return }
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

    mutating func leaveOut(_ line: PlanLine, _ reason: LeftOutLine.Reason) {
        guard leftOut.last?.line != line.number else { return }
        leftOut.append(LeftOutLine(line: line.number, text: line.original, reason: reason))
    }

    mutating func open(_ name: String) {
        if workouts.last?.rows.isEmpty == true {
            workouts.removeLast()
        }
        workouts.append(DraftWorkout(name: name))
        isTalk = false
        circuit = nil
        blockStart = 0
    }

    mutating func append(_ row: RowDraft) {
        if workouts.isEmpty { workouts.append(DraftWorkout()) }
        workouts[workouts.count - 1].rows.append(row)
    }

    var lastRow: RowDraft? {
        workouts.last?.rows.last
    }

    mutating func changeLastRow(_ change: (inout RowDraft) -> Void) {
        guard let workout = workouts.indices.last,
              let row = workouts[workout].rows.indices.last else { return }
        change(&workouts[workout].rows[row])
    }

    // MARK: Lines that aren't exercises

    mutating func readUnsupported(_ text: String, _ line: PlanLine) -> Bool {
        guard PlanWords.isUnsupported(text) else { return false }
        leaveOut(line, .unsupported)
        return true
    }

    /// "Superset 1 (3 rounds):", "3 rounds, rest 60 sec", "Circuit x 4": the rows under it are one
    /// superset.
    mutating func readCircuit(_ text: String, _ line: PlanLine) -> Bool {
        guard let heading = PlanWords.circuit(text) else { return false }
        supersetCount += 1
        if let name = heading.name { open(name) }
        if text.contains(/\dx?\s*-?\s*min\w*\s+rounds?\b/.ignoresCase()) { leaveOut(
            line,
            .unsupported,
        ) }
        circuit = Circuit(id: "s\(supersetCount)", rounds: heading.rounds, rest: heading.rest)
        isTalk = false
        return true
    }

    mutating func readInlineCircuit(_ text: String, _ line: PlanLine) -> Bool {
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

    mutating func readHeading(_ text: String, _ line: PlanLine) -> Bool {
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
    mutating func readRest(_ text: String) -> Bool {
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
}
