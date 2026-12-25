import Foundation

// A plan's text as lines, whatever it was pasted from: markdown and bullets taken off, a table's
// cells made one line each, and what a line is for when it isn't an exercise.

struct PlanLine: Equatable {
    let number: Int
    /// As pasted, trimmed.
    let original: String
    /// Without its bullet, number, checkbox, or markdown.
    var text: String
    /// Marked as a heading: "#", or all bold.
    var isHeading = false
    var isBulleted = false
    /// The workout a table's row says it is in, by a Day column.
    var workout: String?
    /// A table's cells that aren't its numbers: a note, another week.
    var asides: [String] = []
    /// With its sets on the line after.
    var isBeforeNumbers = false
    /// Among exercises, so a name nothing here knows is one too.
    var isInList = false
    /// After an empty line, or first.
    var startsBlock = false

    /// The lines of `text`; an empty one is only a mark on the next.
    static func lines(of text: String) -> [Self] {
        let unified = text.replacing("\r\n", with: "\n").replacing("\r", with: "\n")
            .replacing("\u{2028}", with: "\n")
        var lines: [Self] = []
        var startsBlock = true
        for (index, raw) in unified.split(separator: "\n", omittingEmptySubsequences: false)
            .enumerated()
        {
            var line = Self(number: index + 1, raw: String(raw))
            if line.text.contains(where: { $0.isLetter || $0.isNumber }) {
                line.startsBlock = startsBlock
                lines.append(line)
                startsBlock = false
            } else {
                startsBlock = true
            }
        }
        return PlanTable.unrolled(lines)
    }

    init(number: Int, raw: String) {
        self.number = number
        original = raw.trimmingCharacters(in: .whitespaces)
        var text = String(raw.map { Self.plain[$0] ?? $0 }).filter { !$0.isDecoration }
            .replacing("\u{2014}", with: " - ")
            .trimmingCharacters(in: .whitespaces)
        while text.hasPrefix(">") {
            text = text.dropFirst().trimmingCharacters(in: .whitespaces)
        }
        if text.hasPrefix("#"), let words = text.firstIndex(where: { $0 != "#" }) {
            text = text[words...].trimmingCharacters(in: .whitespaces)
            isHeading = true
        }
        (text, isBulleted) = Self.withoutBullet(text)
        if text.hasPrefix("**") || text.hasPrefix("__") {
            let end = text.trimmingCharacters(in: [":", " "])
            let inside = end.dropFirst(2).dropLast(2)
            isHeading = isHeading
                || end.hasSuffix(text.prefix(2)) && !inside.contains(text.prefix(2)) && !isBulleted
        }
        for mark in ["**", "__", "`", "~~"] {
            text = text.replacing(mark, with: "")
        }
        // A chat's sources and a program's links to a day, "[1]"; a form's dotted line.
        text = text.replacing(/\[\d+\]/, with: "").replacing(/[.…_]{3,}/, with: " ")
        self.text = Self.withoutBullet(text).text.trimmingCharacters(in: .whitespaces)
    }

    /// Spaces, quotes, and dashes in their plain form.
    private static let plain: [Character: Character] = [
        "\u{00A0}": " ", "\u{202F}": " ", "\u{2009}": " ", "\u{2013}": "-", "\u{2212}": "-",
        "\u{2019}": "'", "\u{2018}": "'", "\u{2032}": "'", "\u{201C}": "\"", "\u{201D}": "\"",
        "\u{2033}": "\"",
    ]

    private static func withoutBullet(_ text: String) -> (text: String, isBulleted: Bool) {
        let marks = #/
            ^(?:[-*•‣◦·○●▪–+]\s*\[[\x20xX]?\]|\[[\x20xX]?\]|[☐☑☒✓✔✅□▢]|[-*•‣◦·○●▪]|
            \d{1,2}[.)](?=\s))\s*
        /#
        guard let match = text.prefixMatch(of: marks), !match.isEmpty,
              // "**bold**" isn't a bullet, nor "-5 kg".
              !text.hasPrefix("**")
        else { return (text, false) }
        return (String(text[match.range.upperBound...]), true)
    }
}

extension Character {
    /// An emoji or its joiners, there for show. Digits and signs count as emoji too, so not those.
    fileprivate var isDecoration: Bool {
        unicodeScalars.contains {
            $0.properties.isEmojiPresentation || $0.value == 0xFE0F
                || $0.value > 0x2700 && $0.properties.isEmoji
        }
    }
}

/// A table out of a spreadsheet or a chat, each row made a line the reader reads as any other.
enum PlanTable {
    private enum Column {
        case day
        case exercise
        case sets
        case reps
        case time
        case distance
        case week
        case weight(WeightUnit?)
        case rest
        case effort(String)
        case notes
        case ignored
    }

    /// A row as a line.
    private struct Row {
        let text: String
        /// Cells with no place in the line.
        let asides: [String]
        let day: String?
    }

    static func unrolled(_ lines: [PlanLine]) -> [PlanLine] {
        guard let mark = separator(in: lines) else { return lines }
        var columns: [Column]?
        var day: String?
        return lines.compactMap { line in
            guard let cells = cells(line.original, by: mark) else {
                columns = line.startsBlock ? nil : columns
                return line
            }
            if cells.allSatisfy({ $0.allSatisfy { "-: ".contains($0) } }) { return nil }
            if let header = header(cells) {
                columns = header
                day = nil
                return nil
            }
            var row = line
            guard let columns else {
                row.text = PlanLine(
                    number: line.number,
                    raw: cells.filter { !$0.isEmpty }.joined(separator: " | "),
                ).text
                return row
            }
            let read = text(of: cells, columns)
            day = read.day ?? day
            row.workout = day
            row.text = read.text
            row.asides = read.asides
            row.isHeading = false
            return row
        }
    }

    private static func separator(in lines: [PlanLine]) -> Character? {
        if lines.contains(where: { $0.original.contains("\t") }) { return "\t" }
        let isBarred = lines.contains { cells($0.original, by: "|").flatMap(header) != nil }
        if isBarred || lines.filter({ $0.original.hasPrefix("|") }).count > 1 { return "|" }
        // Commas only under a header that names an exercise column.
        let isSheet = lines.contains { line in
            cells(line.original, by: ",").flatMap(header) != nil
        }
        return isSheet ? "," : nil
    }

    private static func cells(_ line: String, by mark: Character) -> [String]? {
        guard line.contains(mark) else { return nil }
        var cells = [""]
        var isQuoted = false
        for character in line {
            if character == "\"", mark == "," {
                isQuoted.toggle()
            } else if character == mark, !isQuoted {
                cells.append("")
            } else {
                cells[cells.count - 1].append(character)
            }
        }
        cells = cells.map { $0.trimmingCharacters(in: .whitespaces) }
        if mark == "|", line.hasPrefix("|") {
            cells.removeFirst()
            if cells.last?.isEmpty == true { cells.removeLast() }
        }
        return cells
    }

    private static func header(_ cells: [String]) -> [Column]? {
        let columns = cells.map { cell in
            column(PlanLine(number: 0, raw: cell).text.lowercased())
        }
        let hasExercise = columns.contains { if case .exercise = $0 { true } else { false } }
        let hasSets = columns.contains { if case .sets = $0 { true } else { false } }
        let hasReps = columns.contains { if case .reps = $0 { true } else { false } }
        let hasWeek = columns.contains { if case .week = $0 { true } else { false } }
        return hasExercise && (hasSets || hasReps || hasWeek) ? columns : nil
    }

    private static func column(_ name: String) -> Column {
        if let known = titles.first(where: { name.contains($0.title.ignoresCase()) }) {
            return known.column
        }
        if name.contains("kg") { return .weight(.kilograms) }
        if name.contains("lb") { return .weight(.pounds) }
        return name.contains(/weight|load/) ? .weight(nil) : .ignored
    }

    /// What a column's title says it holds, the first that fits.
    private static var titles: [(title: Regex<Substring>, column: Column)] {
        [
            (/exercise|movement|^lift$/, .exercise),
            (/^day$|workout|^session$/, .day),
            (/^rest/, .rest),
            (/^(?:week|wk|sets x|sets\/|sets &)/, .week),
            (/sets|^set$/, .sets),
            (/rep/, .reps),
            (/time|duration/, .time),
            (/distance/, .distance),
            (/rpe/, .effort("RPE")),
            (/rir/, .effort("RIR")),
            (/tempo/, .effort("tempo")),
            (/note|cue|comment/, .notes),
        ]
    }

    /// "Goblet squat: 3 x 10 @ 50 lb, rest 90", from its cells. A cell of a column nothing here
    /// knows goes last, in its own words.
    private static func text(of cells: [String], _ columns: [Column])
        -> Row
    {
        var name = "", sets = "", amount = "", weight = "", rest = "", day: String?
        var extras: [String] = []
        for (cell, column) in zip(cells, columns) where cell.contains(where: \.isUseful) {
            switch column {
            case .exercise: name = cell
            case .day: day = cell
            case .sets: sets = cell
            case .week where !amount.isEmpty: extras.append(cell)
            case .reps, .time, .distance, .week: amount = amount.isEmpty ? cell : amount
            case let .weight(unit):
                let isBare = !cell.contains(where: \.isLetter)
                weight = isBare ? "@ \(cell) \(unit?.rawValue ?? "")" : cell
            case .rest: rest = "rest \(cell)"
            case let .effort(kind): extras.append("\(kind) \(cell)")
            case .notes, .ignored: extras.append(cell)
            }
        }
        let isBareCount = !sets.contains(where: \.isLetter)
        let scheme = sets.isEmpty || amount.isEmpty
            ? (sets.isEmpty ? amount : isBareCount ? "\(sets) sets" : sets)
            : isBareCount ? "\(sets) x \(amount)" : "\(sets) \(amount)"
        let parts = [scheme, weight, rest].filter { !$0.isEmpty }.joined(separator: " ")
        return Row(
            text: PlanLine(number: 0, raw: "\(name): \(parts)").text,
            asides: extras,
            day: day,
        )
    }
}

extension Character {
    fileprivate var isUseful: Bool {
        isLetter || isNumber
    }
}
