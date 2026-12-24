import Foundation
import Testing
@testable import DesignSystem

/// What VoiceOver hears as a set comes up (`RowFocus.spokenUpNext(title:)`): the parts its row's
/// own label reads, name, place, side, figures, and nothing of what follows the set.
@Suite("Up next's words")
struct UpNextWordsTests {
    private static func focus(side: String? = nil, word: String = "Set") -> RowFocus {
        RowFocus(
            place: SetPlace(word: word, number: 2, total: 3, locale: Locale(identifier: "en_US")),
            side: side,
            figures: [.init(number: "10", unit: "reps"), .init(number: "25", unit: "lb")],
            spokenFigures: "10 reps, 25 pounds",
            after: .init(label: "next", "rest 1:00"),
        )
    }

    @Test("A set up reads its name, place, side where it has one, and figures")
    func words() {
        #expect(Self.focus(side: "Left").spokenUpNext(title: "Dumbbell row")
            == "Dumbbell row, Set 2 of 3, Left, 10 reps, 25 pounds")
        #expect(Self.focus(word: "Round").spokenUpNext(title: "Push-up")
            == "Push-up, Round 2 of 3, 10 reps, 25 pounds")
    }
}
