// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// Which of a row's words roll as it is given another exercise, on the frames a hosted row draws:
/// only the ones that change.
@MainActor
@Suite("A swapped row's roll")
struct SwapRollTests {
    private static let width: CGFloat = 326

    @MainActor @Observable
    final class Row {
        var title = "Push-up"
        var subject = "push-up"
        var detail: [String]

        init(detail: [String]) {
            self.detail = detail
        }

        func swap(to title: String, detail: [String]) {
            (self.title, subject, self.detail) = (title, title, detail)
        }
    }

    private struct Host: View {
        let row: Row
        let size: DynamicTypeSize

        var body: some View {
            RowLabel(title: row.title, subject: row.subject, detail: row.detail)
                .frame(width: SwapRollTests.width, alignment: .topLeading)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .dynamicTypeSize(size)
        }
    }

    /// What drew a frame partway, neither as it was nor as it ended.
    private struct Rolled: Equatable {
        var name = false
        var sets = false
        var weight = false
    }

    /// Where the row's name, its sets and reps, and its weight stand.
    private static func areas(sets: String, at size: DynamicTypeSize) -> [CGRect] {
        func measure(_ view: some View) -> CGSize {
            UIHostingController(rootView: view.dynamicTypeSize(size))
                .sizeThatFits(in: CGSize(width: width, height: 1000))
        }
        let name = measure(RowLabel(title: "Push-up", detail: nil)).height.rounded(.up)
        let line = measure(
            Text(AttributedString.monoNumbers(sets, font: .ppRowDetailNumber)).font(.ppRowDetail),
        )
        let isStacked = size.isAccessibilitySize
        let (across, down) = (line.width.rounded(.up) + 2, name + line.height.rounded(.up) + 2)
        return [
            CGRect(x: 0, y: 0, width: width, height: name),
            CGRect(x: 0, y: name, width: isStacked ? width : across, height: down - name),
            isStacked
                ? CGRect(x: 0, y: down, width: width, height: line.height)
                : CGRect(x: across, y: name, width: width - across, height: down - name),
        ]
    }

    private static func ink(of view: UIView, in area: CGRect) -> Data? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        // The window has no scene, so it is never on a screen for `drawHierarchy` to copy; its
        // layers render all the same.
        return UIGraphicsImageRenderer(bounds: area, format: format).image {
            view.layer.render(in: $0.cgContext)
        }.pngData()
    }

    /// Makes `change` in an animation to a row planned as `detail`, and watches most of its roll.
    private static func rolled(
        from detail: [String],
        at size: DynamicTypeSize = .large,
        _ change: (Row) -> Void,
    ) -> Rolled {
        let row = Row(detail: detail)
        let host = UIHostingController(rootView: Host(row: row, size: size))
        host.safeAreaRegions = []
        let window = UIWindow.sceneless(hosting: host, at: .large)
        defer { window.isHidden = true }
        window.settle()
        let areas = areas(sets: detail[0], at: size)
        func inks() -> [Data?] { areas.map { ink(of: host.view, in: $0) } }
        let before = inks()
        withAnimation(.roll) { change(row) }
        var frames: [[Data?]] = []
        let end = Date.now.addingTimeInterval(Motion.roll * 0.75)
        while Date.now < end {
            RunLoop.main.run(mode: .default, before: .now.addingTimeInterval(0.02))
            frames.append(inks())
        }
        let after = inks()
        let partway = areas.indices.map { area in
            frames.contains { $0[area] != before[area] && $0[area] != after[area] }
        }
        return Rolled(name: partway[0], sets: partway[1], weight: partway[2])
    }

    @Test("Only the name rolls where the plan is the same", arguments: [
        DynamicTypeSize.large, .accessibility5,
    ])
    func same(size: DynamicTypeSize) {
        let rolled = Self.rolled(from: ["3 × 10 reps", "20 lb"], at: size) {
            $0.swap(to: "Dip", detail: ["3 × 10 reps", "20 lb"])
        }
        #expect(rolled == Rolled(name: true))
    }

    @Test("Only the weight rolls with the name where it changes, comes, or goes", arguments: [
        (["3 × 10 reps", "20 lb"], ["3 × 10 reps", "45 lb/side"]),
        (["3 × 10 reps"], ["3 × 10 reps", "20 lb"]),
        (["3 × 10 reps", "20 lb"], ["3 × 10 reps"]),
    ])
    func weight(old: [String], new: [String]) {
        let rolled = Self.rolled(from: old) { $0.swap(to: "Dip", detail: new) }
        #expect(rolled == Rolled(name: true, weight: true))
    }

    @Test("Sets and reps roll where they change")
    func sets() {
        let rolled = Self.rolled(from: ["3 × 10 reps"]) { $0.swap(to: "Dip", detail: ["3 × 45s"]) }
        #expect(rolled == Rolled(name: true, sets: true))
    }
}

#endif
