import SwiftUI
import Testing
@testable import DesignSystem

/// What has a row's swipe action built again: SwiftUI may keep the one it built while the new one
/// compares equal (`rowSwipe(_:value:tint:isOn:action:)`), so a change the comparison missed would
/// leave the row with the old words, the old row to act on, or a Remove it should no longer offer.
/// That SwiftUI keeps an equal one has no test: read on the simulator, SwiftUI sometimes ran the
/// body with no compare, and a hosted window did either. What keeps a first layout from building
/// the actions a third time, which SwiftUI logs as a fault, is `RailNodeTests`'.
@Suite("Row swipes")
struct RowSwipeTests {
    private func swipe(
        _ title: LocalizedStringKey = "Remove",
        value: Int = 1,
        tint: Color? = nil,
        isOn: Bool = true,
    ) -> RowSwipe<Int> {
        RowSwipe(title: title, value: value, tint: tint, isOn: isOn) { _ in }
    }

    @Test("A swipe action equals another until its title, value, or tint changes, or it turns off")
    func equalUntilChanged() {
        let (first, again) = (swipe(), swipe())
        #expect(first == again)
        #expect(swipe() != swipe("Delete"))
        #expect(swipe() != swipe(value: 2))
        #expect(swipe() != swipe(tint: .gray))
        #expect(swipe() != swipe(isOn: false))
    }
}
