import SwiftUI
import Testing
@testable import DesignSystem

/// When the rail says a row is in the finger, which holds the workout screen's list still: only
/// while a lift or a node's hold is on, on a row still in the rail, with the app in front. Every
/// other way a hold can end lets the list go.
@Suite("Rail hold")
struct RailHoldTests {
    private let ids: Set<String> = ["a", "b", "c"]

    private func lifted(_ id: String, released: Bool = false) -> RailDragState<String> {
        var drag = RailDragState(lifted: id, origin: .before("c"), slot: .before("c"), grab: 10)
        drag.isReleased = released
        return drag
    }

    private func held(_ id: String) -> RailRegroupState<String> {
        RailRegroupState(held: id, reach: id, fingerY: 0)
    }

    @Test("A row lifted, or a node held, holds the list while the app is in front")
    func holding() {
        #expect(RailDrag.isHolding(drag: lifted("b"), regrouping: nil, in: ids, isActive: true))
        #expect(RailDrag.isHolding(drag: nil, regrouping: held("b"), in: ids, isActive: true))
    }

    @Test("A drop, a row removed mid-hold, or the app leaving the front lets the list go")
    func lettingGo() {
        #expect(!RailDrag.isHolding(drag: nil, regrouping: nil, in: ids, isActive: true))
        #expect(!RailDrag.isHolding(
            drag: lifted("b", released: true),
            regrouping: nil,
            in: ids,
            isActive: true,
        ))
        #expect(!RailDrag.isHolding(drag: lifted("gone"), regrouping: nil, in: ids, isActive: true))
        #expect(!RailDrag.isHolding(drag: nil, regrouping: held("gone"), in: ids, isActive: true))
        #expect(!RailDrag.isHolding(drag: lifted("b"), regrouping: nil, in: ids, isActive: false))
        #expect(!RailDrag.isHolding(drag: nil, regrouping: held("b"), in: ids, isActive: false))
    }
}
