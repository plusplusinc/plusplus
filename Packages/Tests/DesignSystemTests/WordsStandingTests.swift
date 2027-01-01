import Testing
@testable import DesignSystem

@Suite("Words standing in a row")
struct WordsStandingTests {
    @Test("A swap to other words brings new ones in; an edit, or a swap to the same, doesn't")
    func follow() {
        var standing = WordsStanding(subject: "Push-up", text: "3 × 10 reps")
        #expect(standing.follow(subject: "Push-up", text: "3 × 10 reps") == 0)
        // An edit, then a swap that keeps what it left.
        #expect(standing.follow(subject: "Push-up", text: "3 × 12 reps") == 0)
        #expect(standing.follow(subject: "Dip", text: "3 × 12 reps") == 0)
        #expect(standing.follow(subject: "Plank", text: "3 × 45s") == 1)
        // Drawn again, and edited, after it.
        #expect(standing.follow(subject: "Plank", text: "3 × 45s") == 1)
        #expect(standing.follow(subject: "Plank", text: "3 × 30s") == 1)
    }
}
