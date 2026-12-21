import Testing
@testable import DesignSystem

/// How a row takes the time it is handed: each unit a piece, words a piece of their own; and a
/// value handed as text has no pieces.
@Suite("Row values")
struct RowValueTests {
    @Test("A time's units and words are its pieces, the words a word")
    func words() throws {
        let pieces = try #require(RowValue.time(minutes: "1", seconds: "0", words: "per side")
            .pieces)
        #expect(pieces.map(\.id) == ["minutes", "seconds", "per side"])
        #expect(pieces.map(\.text) == ["1m\u{00A0}", "0s\u{00A0}", "per side"])
        #expect(pieces.map(\.isWord) == [false, false, true])
    }

    @Test("Words alone are one piece, a word")
    func wordAlone() throws {
        let pieces = try #require(RowValue.time([], words: "None").pieces)
        #expect(pieces.map(\.text) == ["None"])
        #expect(pieces.map(\.isWord) == [true])
    }

    @Test("A value handed as text, a weight, is not split into pieces")
    func text() {
        #expect(RowValue("25.0\u{00A0}lb").pieces == nil)
        #expect(RowValue("25.0\u{00A0}lb").text == "25.0\u{00A0}lb")
    }
}

extension RowValue {
    /// A time in minutes and seconds as the store hands it over in en_US: "1m 30s", the last
    /// unit taking a no-break space before any words.
    static func time(minutes: String, seconds: String, words: String? = nil) -> Self {
        .time(
            [
                TimePiece(id: "minutes", number: minutes, unit: "m\u{00A0}"),
                TimePiece(id: "seconds", number: seconds, unit: words == nil ? "s" : "s\u{00A0}"),
            ],
            words: words,
        )
    }
}
