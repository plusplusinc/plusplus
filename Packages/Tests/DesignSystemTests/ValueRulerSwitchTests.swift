// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// Where a ruler rests as its sets turn Variable after a finger scrolled it. A step scrolls it by
/// its offset and hid this: a finger leaves it to SwiftUI, whose next layout can move it.
@MainActor
@Suite("Value ruler as its sets turn Variable")
struct ValueRulerSwitchTests {
    @Observable
    final class Row {
        var seconds = 30.0
        var isVariable = false
    }

    private static let range = 5.0 ... 5995.0

    private struct Shown: View {
        @Bindable var row: Row
        var body: some View {
            SetStepLines(
                steps: SetSteps(
                    label: "Time",
                    isTime: true,
                    isVariable: $row.isVariable,
                    lines: (1 ... 3).map { set in
                        .init(
                            id: set,
                            name: "Set \(set)",
                            value: "\(row.seconds)",
                            number: row.seconds,
                            spokenValue: "",
                            canDecrease: true,
                            canIncrease: true,
                            ruler: ValueRuler(
                                value: row.seconds,
                                range: ValueRulerSwitchTests.range,
                                tick: 5,
                                medium: 15,
                                major: 30,
                                spacing: 10,
                            ) { row.seconds = $0 },
                        )
                    },
                    onStep: { _, _ in },
                ),
                isOpen: true,
            )
            .frame(width: 344)
        }
    }

    @Test("A ruler scrolled by hand stays on its value as the sets turn Variable, and back")
    func staysOnItsValue() throws {
        let row = Row()
        let host = UIHostingController(rootView: Shown(row: row))
        host.safeAreaRegions = []
        let window = UIWindow.sceneless(hosting: host, at: .large)
        window.settle()
        let scroll = try #require(window.firstScrollView, "The open row has no ruler")
        let scale = RulerScale(range: Self.range, tick: 5, spacing: 10)
        // As a finger does: begun and ended through the scroll view's delegate.
        scroll.delegate?.scrollViewWillBeginDragging?(scroll)
        scroll.contentOffset.x = scale.offset(of: 975)
        scroll.delegate?.scrollViewDidEndDragging?(scroll, willDecelerate: false)
        window.settle()
        row.seconds = 975
        window.settle()
        try #require(scale.value(at: scroll.contentOffset.x) == 975)
        for isVariable in [true, false] {
            row.isVariable = isVariable
            window.settle()
            let now = try #require(window.firstScrollView)
            #expect(scale.value(at: now.contentOffset.x) == 975)
        }
    }
}

#endif
