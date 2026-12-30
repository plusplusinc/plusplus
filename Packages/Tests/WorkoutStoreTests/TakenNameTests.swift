import Foundation
import Testing
@testable import WorkoutStore

/// One table of names, run through exercises and equipment alike, so the two can never disagree
/// on whether a typed name is taken.
struct TakenNameTests {
    struct Case: CustomTestStringConvertible, Sendable {
        let taken: String
        let typed: String
        let isTaken: Bool

        var testDescription: String {
            "\"\(typed)\" \(isTaken ? "is" : "is not") \"\(taken)\""
        }
    }

    static let cases: [Case] = [
        Case(taken: "Dowel", typed: "dowel", isTaken: true),
        Case(taken: "Dowel", typed: " DOWEL ", isTaken: true),
        Case(taken: "Café row", typed: "cafe row", isTaken: true),
        Case(taken: "Step-up box", typed: "step up box", isTaken: true),
        Case(taken: "Step-up box", typed: "stepupbox", isTaken: true),
        Case(taken: "3-point plank", typed: "3 point plank", isTaken: true),
        Case(taken: "Farmer’s yoke", typed: "Farmer's yoke", isTaken: true),
        Case(taken: "Farmer's yoke", typed: "Farmer’s yoke", isTaken: true),
        Case(taken: "Farmer’s yoke", typed: "farmers yoke", isTaken: true),
        Case(taken: "Blocks", typed: "Block", isTaken: false),
        Case(taken: "Block", typed: "Blocks", isTaken: false),
        Case(taken: "💪", typed: "💪", isTaken: true),
        Case(taken: "💪", typed: " 💪 ", isTaken: true),
        Case(taken: "💪", typed: "💪💪", isTaken: false),
        Case(taken: "💪 day", typed: "💪", isTaken: false),
        // Emoji drawn as emoji by a variation selector, an invisible mark the fold would keep.
        Case(taken: "❤️", typed: "☀️", isTaken: false),
        Case(taken: "🏋️", typed: "🏌️", isTaken: false),
        Case(taken: "❤️", typed: "❤️", isTaken: true),
        Case(taken: "❤️", typed: " ❤️ ", isTaken: true),
        Case(taken: "Curl ❤️", typed: "Curl ☀️", isTaken: true),
        Case(taken: "❤", typed: "❤️", isTaken: true),
        Case(taken: "❤️", typed: "❤", isTaken: true),
        // A keycap keeps only its enclosing mark, no letter or digit.
        Case(taken: "❤️", typed: "#️⃣", isTaken: false),
        Case(taken: "#️⃣", typed: "*️⃣", isTaken: false),
        Case(taken: "💪", typed: "#️⃣", isTaken: false),
        Case(taken: "1", typed: "1️⃣", isTaken: true),
        Case(taken: "Dowel", typed: "   ", isTaken: false),
        Case(taken: "Dowel", typed: "", isTaken: false),
    ]

    @Test("An exercise's name is taken by the shared rule", arguments: cases)
    func exercise(_ row: Case) {
        let exercises = [Exercise(created: CreatedExercise(name: row.taken, muscleGroups: []))]
        #expect(exercises.hasExercise(named: row.typed) == row.isTaken)
        // A name taken is one its search finds, so Create never hides with nothing listed.
        if row.isTaken {
            #expect(exercises.matching(row.typed) == exercises)
        }
    }

    @Test("A piece's name is taken by the shared rule", arguments: cases)
    func piece(_ row: Case) {
        let list = EquipmentList(created: [
            CreatedEquipment(
                id: Equipment(rawValue: "equipment:taken"),
                name: row.taken,
                createdAt: Date(timeIntervalSince1970: 1),
            ),
        ])
        #expect(list.hasPiece(named: row.typed) == row.isTaken)
        if row.isTaken {
            #expect(list.matching(row.typed).contains(Equipment(rawValue: "equipment:taken")))
        }
    }
}
