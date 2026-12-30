// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// Where a ruler rests as its row opens. The UIKit scroll view behind a ruler is made only when
/// it first draws, and it starts at the offset SwiftUI hands it then; a snapshot draws the
/// ruler fresh and open, so it cannot see one laid out shut beforehand.
@MainActor
@Suite("Value ruler opening in its row")
struct ValueRulerOpeningTests {
    @Observable
    final class Row {
        var width: CGFloat = 155
        var isOpen = false
    }

    /// A ruler as the app builds it, and the value it should open on.
    nonisolated struct Ruled: CustomTestStringConvertible, Sendable {
        let value: Double
        let range: ClosedRange<Double>
        let tick: Double
        let medium: Double
        let major: Double
        let spacing: CGFloat

        static func weight(_ value: Double) -> Self {
            Self(value: value, range: 5 ... 1000, tick: 0.5, medium: 2.5, major: 5, spacing: 8)
        }

        static func time(_ minutes: Double, _ seconds: Double) -> Self {
            Self(
                value: minutes * 60 + seconds,
                range: 5 ... 5995,
                tick: 5,
                medium: 15,
                major: 30,
                spacing: 10,
            )
        }

        /// Miles or kilometers, up to `end`.
        static func distance(_ value: Double, to end: Double) -> Self {
            Self(value: value, range: 0.1 ... end, tick: 0.1, medium: 0.5, major: 1, spacing: 10)
        }

        static func meters(_ value: Double) -> Self {
            Self(
                value: value,
                range: 50 ... 50000,
                tick: 50,
                medium: 250,
                major: 500,
                spacing: 10,
            )
        }

        var testDescription: String {
            "\(value) in \(range)"
        }

        @MainActor var ruler: ValueRuler {
            ValueRuler(
                value: value,
                range: range,
                tick: tick,
                medium: medium,
                major: major,
                spacing: spacing,
                onChange: { _ in },
            )
        }
    }

    private struct Shown: View {
        let row: Row
        var ruled = Ruled.weight(25)
        var body: some View {
            ValueRow(
                label: "Weight",
                value: "25.0 lb",
                number: 25,
                spokenValue: "25 pounds",
                isOpen: row.isOpen,
                canDecrease: true,
                canIncrease: true,
                onToggle: { },
                onStep: { _ in },
                ruler: ruled.ruler,
                accessory: EmptyView?.none,
                footer: EmptyView?.none,
            )
            .frame(width: row.width)
        }
    }

    @Test("A ruler laid out shut, narrow then wide, opens on its value", arguments: [
        UIContentSizeCategory.large, .accessibilityExtraExtraExtraLarge,
    ])
    func opensOnItsValue(at category: UIContentSizeCategory) throws {
        let row = Row()
        let host = UIHostingController(rootView: Shown(row: row))
        host.safeAreaRegions = []
        let window = UIWindow.sceneless(hosting: host, at: category)
        window.settle()
        row.width = 370
        window.settle()
        row.isOpen = true
        window.settle()
        let scroll = try #require(window.firstScrollView, "The open row has no ruler")
        let spacing = UIFontMetrics(forTextStyle: .subheadline)
            .scaledValue(for: ValueRuler.weightSpacing, compatibleWith: window.traitCollection)
        let scale = RulerScale(range: 5 ... 1000, tick: 0.5, spacing: spacing)
        #expect(scale.value(at: scroll.contentOffset.x) == 25)
    }

    private nonisolated static let far: [Ruled] = [
        .time(45, 0), .time(59, 55), .time(99, 55), .weight(500), .weight(995),
        .distance(1.5, to: 200), .distance(26.2, to: 200), .distance(200, to: 200),
        .distance(42.2, to: 300), .meters(500), .meters(10000),
    ]

    @Test("A ruler opens on a value far along it", arguments: far, [
        UIContentSizeCategory.large, .accessibilityExtraExtraExtraLarge,
    ])
    func opensFarAlong(_ ruled: Ruled, at category: UIContentSizeCategory) throws {
        let row = Row()
        let host = UIHostingController(rootView: Shown(row: row, ruled: ruled))
        host.safeAreaRegions = []
        let window = UIWindow.sceneless(hosting: host, at: category)
        row.width = 370
        window.settle()
        row.isOpen = true
        window.settle()
        let scroll = try #require(window.firstScrollView, "The open row has no ruler")
        let spacing = UIFontMetrics(forTextStyle: .subheadline)
            .scaledValue(for: ruled.spacing, compatibleWith: window.traitCollection)
        let scale = RulerScale(range: ruled.range, tick: ruled.tick, spacing: spacing)
        let off = scroll.contentOffset.x - scale.offset(of: ruled.value)
        #expect(abs(off) < 1)
        // The tick it would write is the value it opened on, to the last digit.
        #expect(scale.value(at: scroll.contentOffset.x) == ruled.value)
    }
}

#endif
