/// A row's value: its text, and for a time, the pieces an open row rolls, handed over whole by
/// whoever wrote the time, so the row never reads them back out of the text.
public struct RowValue: Equatable, ExpressibleByStringInterpolation {
    /// Nil for a value that isn't a time: a weight ("25.0 lb"), whose number stands apart from
    /// its unit, or a count.
    let pieces: [TimePiece]?
    let text: String
    /// What it reads where `text` doesn't fit its line: a list's range.
    let short: String?
    /// A set's left and right in place of `text`, each after its letter (`SidesValue`).
    let sides: [SideValue]?

    public init(_ text: String, short: String? = nil) {
        pieces = nil
        self.text = text
        self.short = short
        sides = nil
    }

    public init(stringLiteral value: String) {
        self.init(value)
    }

    /// A time: its units in order, each with its number and its unit's text, the space after it
    /// included ("1m\u{00A0}", "35s"), then any `words` after them ("per side"), a piece of
    /// their own, or the words alone ("None").
    public static func time(_ units: [TimePiece], words: String? = nil) -> Self {
        Self(pieces: units + (words.map { [TimePiece(id: $0, number: "", unit: $0)] } ?? []))
    }

    private init(pieces: [TimePiece]) {
        self.pieces = pieces
        text = pieces.map(\.text).joined()
        short = nil
        sides = nil
    }

    /// A set's two sides where they differ: "L 8  R 6".
    public static func sides(_ sides: [SideValue]) -> Self {
        Self(sides: sides)
    }

    private init(sides: [SideValue]) {
        pieces = nil
        text = sides.map { "\($0.letter) \($0.value ?? "–")" }.joined(separator: " ")
        short = nil
        self.sides = sides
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
