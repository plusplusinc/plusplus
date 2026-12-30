import Testing
@testable import DesignSystem

/// SwiftUI draws one of two pieces that share an id twice: "0m 25s–1m 0s" read "0m 25s–0m 0s".
@MainActor
@Suite("A value in pieces")
struct PiecedValueTests {
    @Test(
        "Its pieces are told apart, and read as the value does",
        arguments: [
            "0m 25s–1m 0s", "1m 30s–2m 30s", "1h 5m–2h 0m", "45s–1m", "6–12 reps",
            "30s, 1m 0s, 1m 30s per side", "107.5, 110.0, 112.5 lb/side", "Bodyweight",
        ],
    )
    func pieces(text: String) {
        let entries = PiecedValue.entries(of: text)
        for entry in entries {
            #expect(Set(entry.pieces.map(\.id)).count == entry.pieces.count)
        }
        let drawn = entries.flatMap(\.pieces).map { $0.digits + $0.words }.joined()
        #expect(drawn == text)
    }
}
