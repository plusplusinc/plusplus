import SwiftUI
import Testing
@testable import DesignSystem

/// When the rail says a row is in the finger, which holds the workout screen's list still: only
/// while a lift or a node's hold is on, on a row still in the rail. Every other way a hold can
/// end lets the list go.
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

    private func isHolding(
        _ drag: RailDragState<String>?,
        _ regrouping: RailRegroupState<String>?,
    ) -> Bool {
        RailDrag.isHolding(drag: drag, regrouping: regrouping, has: ids.contains)
    }

    @Test("A row lifted, or a node held, holds the list")
    func holding() {
        #expect(isHolding(lifted("b"), nil))
        #expect(isHolding(nil, held("b")))
    }

    @Test("A drop, or a row removed mid-hold, lets the list go")
    func lettingGo() {
        #expect(!isHolding(nil, nil))
        #expect(!isHolding(lifted("b", released: true), nil))
        #expect(!isHolding(lifted("gone"), nil))
        #expect(!isHolding(nil, held("gone")))
    }
}
