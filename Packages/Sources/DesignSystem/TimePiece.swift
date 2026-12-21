/// A row's value: its text, and for a time, the pieces an open row rolls, handed over whole by
/// whoever wrote the time, so the row never reads them back out of the text.
public struct RowValue: Equatable, ExpressibleByStringInterpolation {
    /// Nil for a value that isn't a time: a weight ("25.0 lb"), whose number stands apart from
    /// its unit, or a count.
    let pieces: [TimePiece]?
    let text: String

    public init(_ text: String) {
        pieces = nil
        self.text = text
    }

    public init(stringLiteral value: String) {
        self.init(value)
    }

    /// A time: its units in order, each with its number and its unit's text, the separator
    /// after it included ("1m\u{00A0}", "35s"), then any `words` after them ("per side"), or the
    /// words alone ("None"). The last unit before words takes a no-break space, so the words
    /// are a piece of their own.
    public static func time(_ units: [TimePiece], words: String? = nil) -> Self {
        var pieces = units
        if let words {
            if let last = pieces.popLast() {
                pieces.append(TimePiece(
                    id: last.id,
                    number: last.number,
                    unit: last.unit + noBreakSpace,
                ))
            }
            pieces.append(TimePiece(id: words, number: "", unit: words))
        }
        return Self(pieces: pieces)
    }

    private init(pieces: [TimePiece]) {
        self.pieces = pieces
        text = pieces.map(\.text).joined()
    }
}

/// One unit of a time as a value row writes it, "1m" or "35s", identified by its unit so the
/// same unit keeps its view as the time changes shape ("55s" to "0m 55s"); or the words after
/// a time ("per side"), or in place of one ("None").
public struct TimePiece: Identifiable, Equatable, Sendable {
    public let id: String
    let number: String
    let unit: String

    public init(id: String, number: String, unit: String) {
        self.id = id
        self.number = number
        self.unit = unit
    }

    var text: String {
        number + unit
    }

    /// Words with no number ("None", "per side").
    var isWord: Bool {
        number.isEmpty
    }
}
