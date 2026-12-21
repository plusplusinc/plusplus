import Testing
@testable import DesignSystem

/// How a row lays out the time it is handed: each unit a piece, words a piece of their own; and
/// a value handed as text has no pieces.
@Suite("Row values")
struct RowValueTests {
    private let minute = TimePiece(id: "minutes", number: "1", unit: "m\u{00A0}")
    private let second = TimePiece(id: "seconds", number: "0", unit: "s")

    @Test("A time's words are one piece, a word, after a no-break space")
    func words() throws {
        let pieces = try #require(RowValue.time([minute, second], words: "per side").pieces)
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
