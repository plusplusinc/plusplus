// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

@Suite("A title small in the bar, drawn")
@MainActor
struct BarTitleSnapshotTests {
    @Test("One line, two, two smaller, and cut after that, in the room beside a day")
    func names() {
        assertThemedSnapshots(
            of: VStack(alignment: .leading, spacing: Spacing.md) {
                ForEach([
                    "Legs",
                    "Upper body",
                    "Don\u{2019}t feel like an old man yet",
                    "Core and upper body with a warm-up for old backs",
                ], id: \.self) { name in
                    HStack {
                        BarTitle(name, isShown: true) { }.frame(width: 100)
                        BarTitle(name, isShown: true) { }.frame(width: 184)
                    }
                }
            }
            .padding(Spacing.md)
            .background(Color.pp(.background)),
            width: 390,
            includingLight: true,
        )
    }
}

#endif
