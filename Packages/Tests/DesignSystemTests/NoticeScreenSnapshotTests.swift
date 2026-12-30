// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import Foundation
import SwiftUI
import Testing
@testable import DesignSystem

/// The screen in place of the app when it can't open what it saved: the green mark, the title,
/// the words under it centered above the key, and at the largest size the words running on
/// under the key, to be scrolled.
@Suite("Notice screen snapshots")
struct NoticeScreenSnapshotTests {
    @Test("The mark, the title, and the words centered above the one key")
    func notice() {
        assertThemedSnapshots(
            of: NoticeScreen(
                title: "Your workouts are safe",
                message: "A newer version of PlusPlus saved them.\nUpdate to open them.",
                key: "Update PlusPlus",
            ) { }
                .frame(height: 760),
            width: 390,
            includingLight: true,
        )
    }
}

#endif
