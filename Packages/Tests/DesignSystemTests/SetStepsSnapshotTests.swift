// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// A value row whose sets can differ: the choice over its keys, a line for each set in place of
/// them, and the header listing them all. At AX5 a line's name goes over its keys.
@MainActor
@Suite("Constant or Variable")
struct SetStepsSnapshotTests {
    private static let width: CGFloat = 390

    private func assertRow(
        _ view: some View,
        includingLight: Bool = false,
        testName: String = #function,
    ) {
        assertThemedSnapshots(
            of: view.padding(Spacing.sm).background(Color.pp(.background)),
            width: Self.width,
            includingLight: includingLight,
            testName: testName,
        )
    }

    @Test("Reps, Variable: each set's own keys, the first on its card")
    func repsVariable() {
        assertRow(SetStepsFixture().row("12, 10, 8"), includingLight: true)
    }

    @Test("Weight, Variable: the ruler under the set picked, on its card")
    func weightOnTheSecondSet() {
        assertRow(SetStepsFixture.weight().lines(picked: 2), includingLight: true)
    }

    @Test("Weight, Constant: the choice over the one pair of keys and their ruler")
    func weightConstant() {
        assertRow(SetStepsFixture.weight(isVariable: false).row("35.0 lb"), includingLight: true)
    }

    @Test("Times of ten minutes and more keep clear of their keys")
    func times() {
        var fixture = SetStepsFixture()
        fixture.label = "Time"
        fixture.isTime = true
        fixture.values = ["18m\u{00A0}20s", "10m\u{00A0}0s", "9m\u{00A0}55s"]
        assertRow(fixture.lines(picked: 1))
    }

    @Test("A superset's rounds, and numbers too long for one line at the largest size")
    func rounds() {
        var fixture = SetStepsFixture.weight()
        fixture.word = "Round"
        fixture.values = ["107.5", "110.0", "112.5"]
        assertRow(fixture.row("107.5, 110.0, 112.5 lb/side"))
    }

    @Test("Done a side at a time, one set's sides apart, its name beside both")
    func sides() {
        var fixture = SetStepsFixture.weight()
        fixture.values = ["22.5", "22.5", "22.5"]
        fixture.rights = [0: "25.0"]
        fixture.isDone = true
        assertRow(fixture.row(.sides([
            .init(letter: "L", value: "22.5"),
            .init(letter: "R", value: "25.0\u{00A0}lb/side"),
        ])), includingLight: true)
    }

    @Test("Times by side, one of them never logged")
    func sideNotLogged() {
        var fixture = SetStepsFixture()
        fixture.label = "Time"
        fixture.isTime = true
        fixture.values = ["1m\u{00A0}30s", "1m\u{00A0}30s"]
        fixture.rights = [1: nil]
        fixture.isDone = true
        assertRow(fixture.row(.sides([
            .init(letter: "L", value: "1m\u{00A0}30s"),
            .init(letter: "R", value: nil),
        ])))
    }

    @Test("Closed, more sets than a line lists read their range")
    func closedRange() {
        var fixture = SetStepsFixture()
        fixture.values = ["12", "12", "10", "10", "8", "6"]
        assertRow(fixture.row("6–12", isOpen: false))
    }
}

#endif
