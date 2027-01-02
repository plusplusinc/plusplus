// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

@MainActor
@Suite("A slider with two ends, to VoiceOver")
struct RangeSliderAccessibilityTests {
    @Test("Each end reads its meaning and its number, and moves by one, carrying the other")
    func endsAdjust() throws {
        let model = Model()
        let host = UIHostingController(rootView: Hosted(model: model))
        let window = UIWindow.sceneless(hosting: host, at: .large)
        defer { window.isHidden = true }
        try AccessibilityTree.whileOn {
            window.settle()
            let ends = {
                AccessibilityTree.leaves(under: host.view)
                    .filter { $0.accessibilityTraits.contains(.adjustable) }
            }
            let read = {
                ends().map { "\($0.accessibilityLabel ?? "") \($0.accessibilityValue ?? "")" }
            }
            #expect(read() == ["Easiest 3", "Hardest 4"])
            try #require(ends().first).accessibilityIncrement()
            window.settle()
            #expect(read() == ["Easiest 4", "Hardest 4"])
            try #require(ends().first).accessibilityIncrement()
            window.settle()
            #expect(read() == ["Easiest 5", "Hardest 5"])
            try #require(ends().last).accessibilityIncrement()
            try #require(ends().last).accessibilityDecrement()
            window.settle()
            #expect(read() == ["Easiest 4", "Hardest 4"])
        }
    }

    @Observable
    final class Model {
        var range = 3 ... 4
    }

    private struct Hosted: View {
        @Bindable var model: Model

        var body: some View {
            RangeSlider(
                scale: 1 ... 5,
                range: $model.range,
                marked: nil,
                lowest: "Easiest",
                highest: "Hardest",
            )
        }
    }
}
#endif
