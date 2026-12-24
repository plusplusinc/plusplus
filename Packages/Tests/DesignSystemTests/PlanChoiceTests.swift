import Testing
@testable import DesignSystem

@Suite("A choice between the plan and what was done")
struct PlanChoiceTests {
    @Test("VoiceOver hears which way what was done went, as the color and the arrow show it")
    func spokenDone() {
        func spoken(_ standing: PlanStanding?) -> String {
            PlanChoice.Part(
                planned: "135 lb",
                done: [.init("145", .more)],
                unit: " lb",
                standing: standing,
            ).spokenDone
        }
        #expect(spoken(.more) == "145 lb, over plan")
        #expect(spoken(.less) == "145 lb, under plan")
        #expect(spoken(nil) == "145 lb, over and under plan")
        #expect(spoken(.same) == "145 lb")
    }
}
