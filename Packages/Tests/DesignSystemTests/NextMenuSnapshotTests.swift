// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// The workout screen's line under the name (`NextMenu`), in each of its states under a long
/// name: "Today" green, a weekday gray, "Done today" purple, "Not scheduled" quieter; and its
/// touch room, which the layout never sees.
@Suite("The workout screen's next line, drawn")
@MainActor
struct NextMenuSnapshotTests {
    private func line(_ next: WorkoutRow.Next, _ item: NextMenu.Item) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(verbatim: "Don\u{2019}t feel like an old man yet")
                .font(.ppWorkoutName)
                .foregroundStyle(.pp(.textPrimary))
            NextMenu(next, spoken: "", item: item) { }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @Test("Today green, Thursday gray, Done today purple, Not scheduled quieter")
    func states() {
        let lines = VStack(alignment: .leading, spacing: Spacing.lg) {
            line(.up("Today"), .viewRoutine)
            line(.coming("Thursday"), .viewRoutine)
            line(.doneToday, .viewRoutine)
            line(.notScheduled, .addToRoutine)
        }
        .padding(Spacing.md)
        .background(Color.pp(.background))
        assertThemedSnapshots(of: lines, width: 390, includingLight: true)
    }

    @Test("The touch room around the words takes no room in the layout")
    func touchRoomOutOfLayout() {
        let menu = UIHostingController(
            rootView: NextMenu(.coming("Thursday"), spoken: "", item: .viewRoutine) { },
        )
        let words = UIHostingController(rootView: Text(verbatim: "Thursday").font(.ppRowDetail))
        let proposed = CGSize(width: 390, height: 1000)
        let menuSize = menu.sizeThatFits(in: proposed)
        let wordsSize = words.sizeThatFits(in: proposed)
        #expect(abs(menuSize.height - wordsSize.height) < 0.5)
        #expect(abs(menuSize.width - wordsSize.width) < 0.5)
    }
}

#endif
