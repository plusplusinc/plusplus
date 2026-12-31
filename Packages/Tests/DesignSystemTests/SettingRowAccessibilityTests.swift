// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// What VoiceOver reads for a Settings row, and what it can reach in it.
@MainActor
@Suite("Setting row's accessibility")
struct SettingRowAccessibilityTests {
    @Test("A row is one button that reads its name, its value, and whether it is open")
    func readsAsOne() throws {
        var toggles = 0
        for (isOpen, state) in [(false, "collapsed"), (true, "expanded")] {
            let nodes = try AccessibilityTree.nodes(of: row(isOpen: isOpen) { toggles += 1 })
            let element = try #require(
                nodes.first { $0.accessibilityLabel == "Reminders" },
                "No element labeled Reminders in \(nodes.compactMap(\.accessibilityLabel))",
            )
            #expect(element.accessibilityValue == "10 min before, \(state)")
            #expect(element.accessibilityTraits.contains(.button))
            #expect(element.accessibilityActivate())
        }
        #expect(toggles == 2)
    }

    @Test("A closed row's switch and body leave the tree, and open, they're in it")
    func closedLeavesItsBodyOut() throws {
        for isOpen in [false, true] {
            let nodes = try AccessibilityTree.nodes(of: row(isOpen: isOpen) { })
            let hasSwitch = nodes.contains { $0.accessibilityTraits.contains(.toggleButton) }
            let hasBody = nodes.contains { $0.accessibilityLabel == "Earlier" }
            #expect(hasSwitch == isOpen)
            #expect(hasBody == isOpen)
        }
    }

    /// Not enabled is what VoiceOver reads as dimmed.
    @Test("Off, what the row opens to is read as dimmed")
    func offReadsAsDimmed() throws {
        for isOn in [true, false] {
            let nodes = try AccessibilityTree.nodes(of: row(isOpen: true, isOn: isOn) { })
            let body = try #require(nodes.first { $0.accessibilityLabel == "Earlier" })
            #expect(body.accessibilityTraits.contains(.notEnabled) == !isOn)
        }
    }

    private func row(
        isOpen: Bool,
        isOn: Bool = true,
        onToggle: @escaping () -> Void,
    ) -> some View {
        SettingRow(
            "Reminders",
            value: isOn ? "10 min before" : "Off",
            dial: ("10 min before", 10),
            isOff: !isOn,
            isOn: .constant(isOn),
            isOpen: isOpen,
            onToggle: onToggle,
        ) {
            Button("Earlier") { }
                .dimmedWhileOff(!isOn)
        }
        .frame(width: 402)
    }
}

#endif
