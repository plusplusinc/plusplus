import Foundation

extension PlanReader {
    /// Whether a line among tips is an exercise after all: a name it knows and its sets, no more.
    func isPlainlyExercise(_ text: String) -> Bool {
        let reading = LineReading(text)
        return reading.hasScheme && reading.sets != nil && reading.words.isEmpty
            && names.match(reading.name) != nil
    }

    mutating func readExercise(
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
        if !isSaid, match != nil, circuit == nil,
           !PlanWords.isOnlyName(piece.text, reading) { return false }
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
    mutating func readMore(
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
}
