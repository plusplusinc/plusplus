import Testing
@testable import DesignSystem

@Suite("A Routine row's line of exercises")
struct OrderRowLineTests {
    @Test("Only the named exercises show, fewer each try, the +N counting every one not named")
    func candidates() {
        let candidates = OrderRow.exerciseCandidates(["Squat", "Row"], of: 5)
        #expect(candidates == ["Squat, Row +3", "Squat +4", "+5"])
    }

    @Test("With every exercise named, the longest try has no +N")
    func allNamed() {
        #expect(OrderRow.exerciseCandidates(["Squat", "Row"], of: 2).first == "Squat, Row")
    }
}
