import SwiftUI
import Testing
@testable import DesignSystem

/// When the app has come back from the background, read from its scene phases in the order
/// iOS sends them.
@Suite("Coming back from the background")
struct SceneReturnTests {
    /// What `phases`, fed in order, answer.
    private func answers(_ phases: [ScenePhase]) -> [Bool] {
        var sceneReturn = SceneReturn()
        return phases.map { sceneReturn.comesBack(at: $0) }
    }

    @Test("Home and back, through inactive both ways, comes back once, at active")
    func homeAndBack() {
        #expect(answers([.inactive, .background, .inactive, .active])
            == [false, false, false, true])
    }

    @Test(
        "Notification Center pulled over the app and let go, never in the background, is no return",
    )
    func pullDown() {
        #expect(answers([.inactive, .active]) == [false, false])
    }

    @Test("Background straight to active comes back too")
    func straightBack() {
        #expect(answers([.background, .active]) == [false, true])
    }

    @Test("A pull-down after a return is no second return")
    func onceEach() {
        #expect(answers([.background, .inactive, .active, .inactive, .active])
            == [false, false, true, false, false])
    }

    @Test("""
    A scene built in the background hasn't left it until its first phase after, and has for good \
    then, a trip Home included
    """)
    func leavesBackground() {
        var sceneReturn = SceneReturn()
        let left = [ScenePhase.background, .inactive, .active, .background].map {
            _ = sceneReturn.comesBack(at: $0)
            return sceneReturn.hasLeftBackground
        }
        #expect(left == [false, true, true, true])
    }
}
