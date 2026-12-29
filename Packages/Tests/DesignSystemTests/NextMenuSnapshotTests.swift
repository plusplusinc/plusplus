// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// The workout screen's line under the name: the day's capsule (`NextMenu`) in each of its
/// states, "Today" green, a weekday white, "Done today" purple, "Not scheduled" white, with
/// the workout's length after it (`DayAndLength`) and the equipment's labels (`Tags`) at the
/// trailing edge, or under the two where they don't fit whole (`BesideOrUnder`); and the capsule's
/// touch room, which the layout never sees.
@Suite("The workout screen's next line, drawn")
@MainActor
struct NextMenuSnapshotTests {
    private func line(
        _ next: WorkoutRow.Next,
        _ item: NextMenu.Item,
        needs: [String],
    ) -> some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text(verbatim: "Don\u{2019}t feel like an old man yet")
                .font(.ppWorkoutName)
                .foregroundStyle(.pp(.textPrimary))
            BesideOrUnder {
                DayAndLength(length: "42 min") { NextMenu(next, spoken: "", item: item) { } }
                Tags(needs)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @Test(
        "Today green, Thursday white, Done today purple, Not scheduled white, beside the equipment",
    )
    func states() {
        let lines = VStack(alignment: .leading, spacing: Spacing.lg) {
            line(.up("Today"), .viewRoutine, needs: ["Dumbbells", "Barbell"])
            line(.coming("Thursday, 6:00 PM"), .viewRoutine, needs: ["Bench"])
            line(.doneToday, .viewRoutine, needs: ["Bench"])
            line(
                .notScheduled,
                .addToRoutine,
                needs: ["Dumbbells", "Kettlebell", "Barbell", "Band", "Pull-up bar"],
            )
        }
        .padding(Spacing.md)
        .background(Color.pp(.background))
        assertThemedSnapshots(of: lines, width: 390, includingLight: true)
    }

    /// Wider than its room, the capsule widened the whole workout screen, whose key and + then
    /// ran past both edges.
    @Test(
        "At the largest text the capsule keeps to the narrowest iPhone's width",
        arguments: [WorkoutRow.Next.notScheduled, .coming("Wednesday, Dec 16, 12:30 PM")],
    )
    func fitsNarrowPhone(next: WorkoutRow.Next) {
        let room: CGFloat = 375 - 2 * Spacing.md
        let menu = UIHostingController(
            rootView: NextMenu(next, spoken: "", item: .viewRoutine) { }
                .dynamicTypeSize(.accessibility5),
        )
        #expect(menu.sizeThatFits(in: CGSize(width: room, height: 1000)).width <= room)
    }

    @Test("The longest day, on the narrowest iPhone: whole, on two lines at the largest text")
    func longestDay() {
        let day = WorkoutRow.Next.coming("Wednesday, Dec 16, 12:30 PM")
        let menu = DayAndLength(length: "105 min") {
            NextMenu(day, spoken: "", item: .viewRoutine) { }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Spacing.md)
        .background(Color.pp(.background))
        assertThemedSnapshots(of: menu, width: 375)
    }

    @Test("The touch room around the capsule takes no room in the layout")
    func touchRoomOutOfLayout() {
        let menu = UIHostingController(
            rootView: NextMenu(.coming("Thursday"), spoken: "", item: .viewRoutine) { },
        )
        let capsule = UIHostingController(rootView: NextMenu.capsule(.coming("Thursday")))
        let proposed = CGSize(width: 390, height: 1000)
        let menuSize = menu.sizeThatFits(in: proposed)
        let capsuleSize = capsule.sizeThatFits(in: proposed)
        #expect(abs(menuSize.height - capsuleSize.height) < 0.5)
        #expect(abs(menuSize.width - capsuleSize.width) < 0.5)
    }
}

#endif
