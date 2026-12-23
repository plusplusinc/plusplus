import Testing
@testable import DesignSystem

@MainActor
@Suite("Title edit")
struct TitleEditTests {
    @Test("Asking for the end leaves the edit open until the field has given up focus")
    func endWaitsForTheField() {
        var edit = TitleEdit()
        edit.fieldFocus(is: true)
        edit.end()
        #expect(edit.isEditing)
        #expect(edit.request == .end)
        edit.fieldFocus(is: false)
        #expect(edit == TitleEdit())
    }

    @Test("A touch outside a title at rest changes nothing, so it redraws nothing")
    func endAtRest() {
        var edit = TitleEdit()
        edit.end()
        #expect(edit == TitleEdit())
    }
}
