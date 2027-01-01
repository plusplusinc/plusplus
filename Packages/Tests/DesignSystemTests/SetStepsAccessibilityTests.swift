// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// What VoiceOver reads for a row whose sets can differ: Variable, an adjustable element a set;
/// Constant, the row's two keys and no set.
@MainActor
@Suite("Constant or Variable's accessibility")
struct SetStepsAccessibilityTests {
    private func nodes(_ view: some View) throws -> [NSObject] {
        try AccessibilityTree.nodes(of: view.frame(width: 390))
    }

    @Test("Each set is one adjustable element with its number, and steps that set alone")
    func setsStep() throws {
        var steps: [String] = []
        var fixture = SetStepsFixture()
        fixture.onStep = { steps.append("\($0) \($1)") }
        let nodes = try nodes(fixture.lines(picked: 2))
        let sets = try (1 ... 3).map { set in
            try #require(nodes.first { $0.accessibilityLabel == "Set \(set)" })
        }
        #expect(sets.map(\.accessibilityValue) == ["12 reps", "10 reps", "8 reps"])
        #expect(sets.map { $0.accessibilityTraits.contains(.adjustable) } == [true, true, true])
        #expect(sets.map { $0.accessibilityTraits.contains(.selected) } == [false, true, false])
        sets[2].accessibilityIncrement()
        sets[1].accessibilityDecrement()
        #expect(steps == ["3 increase", "2 decrease"])
    }

    @Test("A set's sides are an element each, with the menu's other choice as an action")
    func sides() throws {
        var splits: [String] = []
        var fixture = SetStepsFixture()
        fixture.values = ["12", "10"]
        fixture.rights = [1: "8"]
        fixture.onSplit = { splits.append("\($0) \($1)") }
        let nodes = try nodes(fixture.lines(picked: 1))
        let lines = try ["Set 1", "Set 2, left", "Set 2, right"].map { name in
            try #require(nodes.first { $0.accessibilityLabel == name })
        }
        #expect(lines.map(\.accessibilityValue) == ["12 reps", "10 reps", "8 reps"])
        #expect(lines.map { $0.accessibilityTraits.contains(.adjustable) } == [true, true, true])
        let actions = lines.map { $0.accessibilityCustomActions?.first }
        #expect(actions.map { $0?.name } == ["Left and right", "One number", "One number"])
        for action in actions {
            let action = try #require(action)
            _ = action.actionHandler?(action)
        }
        #expect(splits == ["1 true", "2 false", "2 false"])
        // The left's has the name beside both, and its frame stays off the right's.
        #expect(!lines[1].accessibilityFrame.intersects(lines[2].accessibilityFrame))
    }

    @Test("A side never logged says so, with nothing to step and no menu")
    func sideNotLogged() throws {
        var fixture = SetStepsFixture()
        fixture.values = ["12"]
        fixture.rights = [0: nil]
        let nodes = try nodes(fixture.lines(picked: 1))
        let right = try #require(nodes.first { $0.accessibilityLabel == "Set 1, right" })
        #expect(right.accessibilityValue == "not logged")
        #expect(!right.accessibilityTraits.contains(.adjustable))
        #expect(right.accessibilityCustomActions?.isEmpty != false)
    }

    @Test("The choice reads what it is for, and which is picked", arguments: [false, true])
    func choice(isVariable: Bool) throws {
        let nodes = try nodes(SetStepsFixture.weight(isVariable: isVariable).row("35.0 lb"))
        let picked = nodes.filter { $0.accessibilityTraits.contains(.selected) }
            .compactMap(\.accessibilityLabel)
        #expect(picked.contains(isVariable ? "Variable" : "Constant"))
        #expect(!picked.contains(isVariable ? "Constant" : "Variable"))
        // Beside the row's own element, a button, and its text.
        #expect(nodes.contains {
            $0.accessibilityLabel == "Weight"
                && $0.accessibilityTraits.isDisjoint(with: [.button, .staticText])
        })
    }

    @Test("Constant, the row has its two keys and names no set; closed, not even those")
    func constant() throws {
        let fixture = SetStepsFixture.weight(isVariable: false)
        let open = try nodes(fixture.row("35.0 lb")).compactMap(\.accessibilityLabel)
        #expect(open.filter { ["Decrease", "Increase"].contains($0) } == ["Decrease", "Increase"])
        #expect(!open.contains { $0.hasPrefix("Set ") })
        let closed = try nodes(fixture.row("35 lb", isOpen: false)).compactMap(\.accessibilityLabel)
        let stepper = ["Decrease", "Increase", "Constant", "Variable", "Set 1"]
        #expect(closed.allSatisfy { !stepper.contains($0) })
    }
}

#endif
