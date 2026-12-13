// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// What VoiceOver is offered on a row with a swipe, as automation and `axe describe-ui` read it:
/// its Remove while the swipe is on, and none once it is off, as on the current exercise, which
/// has no swipe. A row only disabled kept Remove among its actions.
@MainActor
@Suite("Row swipe's accessibility")
struct RowSwipeAccessibilityTests {
    /// Which of two rows is the current exercise, changed after the first layout as a workout
    /// moving on changes it.
    @Observable
    final class Current {
        var name = "Squat"
    }

    /// Two rows in a swipe container, each with its swipe on unless it is the current one, and
    /// disabled with it off, as the workout screen's rows are.
    struct Rows: View {
        let current: Current

        var body: some View {
            VStack {
                ForEach(["Squat", "Plank"], id: \.self) { name in
                    Button(name) { }
                        .rowSwipe("Remove", value: name, isOn: name != current.name) { _ in }
                        .disabled(name == current.name)
                }
            }
            .frame(width: 402)
            .swipeActionsContainer()
        }
    }

    /// The custom actions' names on the row labeled `name`.
    private func actions(on name: String, under root: UIView) throws -> [String] {
        let row = try #require(
            AccessibilityTree.leaves(under: root).first { $0.accessibilityLabel == name },
            "No row named \(name) in the tree",
        )
        return (row.accessibilityCustomActions ?? []).map(\.name)
    }

    @Test("The current row offers no Remove, a resting one does, and both follow a move on")
    func removeOnlyOnRestingRows() throws {
        try AccessibilityTree.whileOn {
            let current = Current()
            let host = UIHostingController(rootView: Rows(current: current))
            let window = UIWindow.sceneless(hosting: host, at: .large)
            defer { window.isHidden = true }
            window.settle()
            try #expect(actions(on: "Squat", under: host.view) == [])
            try #expect(actions(on: "Plank", under: host.view) == ["Remove"])

            current.name = "Plank"
            window.settle()
            try #expect(actions(on: "Squat", under: host.view) == ["Remove"])
            try #expect(actions(on: "Plank", under: host.view) == [])
        }
    }
}

#endif
