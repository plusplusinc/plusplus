// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// A paused workout's keys: End, narrow and gray, left of the wide light key, and what VoiceOver
/// reads for them. When they show is `LiveWorkoutKeyTests`'.
@MainActor
@Suite("A paused workout's keys")
struct PausedKeysTests {
    private static func keys(_ text: String, spoken: String) -> some View {
        PausedKeys(text: text, spoken: spoken, onEnd: { }, onKey: { })
            .padding(Spacing.md)
            .background(Color.pp(.background))
    }

    @Test("End left of Continue")
    func continues() {
        assertThemedSnapshots(
            of: Self.keys("Continue", spoken: "Continue workout"),
            width: 402,
            includingLight: true,
        )
    }

    @Test("End left of Finish workout, which wraps at the largest text size")
    func finishes() {
        assertThemedSnapshots(
            of: Self.keys("Finish workout", spoken: "Finish workout"),
            width: 402,
        )
    }

    @Test("They read as End workout, then Continue workout")
    func spoken() throws {
        let keys = Self.keys("Continue", spoken: "Continue workout")
        let buttons = try AccessibilityTree.nodes(of: keys.frame(width: 402))
            .filter { $0.accessibilityTraits.contains(.button) }
        #expect(buttons.map(\.accessibilityLabel) == ["End workout", "Continue workout"])
    }
}

#endif
