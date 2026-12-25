// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// What the clock's wheels report as they turn, hosted in a window. Turned in code and not
/// settled, a wheel is as in a finger's spin: at a new row, with `didSelectRow` still to come.
@MainActor
@Suite("The clock's wheels")
struct ClockWheelTests {
    /// A wheel on screen, and what it has reported.
    @MainActor
    private final class Stage {
        var reported: [Int] = []
        let host = UIHostingController(rootView: AnyView(EmptyView()))
        let window: UIWindow

        init(at minutes: Int, locale: String = "en_US") {
            window = .sceneless(hosting: host, at: .large)
            host.rootView = AnyView(ClockWheel(
                label: "Monday",
                minutes: minutes,
                step: 5,
                locale: Locale(identifier: locale),
            ) { [weak self] in self?.reported.append($0) })
            window.settle()
        }

        func wheel() throws -> ClockWheelView {
            func find(in view: UIView) -> ClockWheelView? {
                (view as? ClockWheelView) ?? view.subviews.lazy.compactMap { find(in: $0) }.first
            }
            return try #require(find(in: window))
        }

        /// Turns a wheel by `rows`, and settles it there unless it is still to be turning.
        func turn(_ component: Int, by rows: Int, settling: Bool = true) throws {
            let wheel = try wheel()
            let row = wheel.selectedRow(inComponent: component) + rows
            wheel.selectRow(row, inComponent: component, animated: !settling)
            if settling {
                wheel.pickerView(wheel, didSelectRow: row, inComponent: component)
            }
        }

        func close() {
            host.rootView = AnyView(EmptyView())
            window.settle()
        }
    }

    @Test("Closed before a turn settles, it reports the time turned to")
    func closedMidTurn() throws {
        let stage = Stage(at: 1080)
        defer { stage.window.isHidden = true }
        try stage.turn(0, by: 3, settling: false)
        try stage.turn(1, by: 2, settling: false)
        #expect(stage.reported.isEmpty)
        stage.close()
        #expect(stage.reported == [21 * 60 + 10])
    }

    /// The period's wheel turns on after the hour's: read where it was, noon would be midnight.
    @Test("The app left before a turn settles, it reports the time at once, past noon too")
    func leftMidTurn() throws {
        for (start, landed) in [(1080, 19 * 60), (11 * 60, 12 * 60)] {
            for settling in [false, true] {
                let stage = Stage(at: start)
                defer { stage.window.isHidden = true }
                try stage.turn(0, by: 1, settling: settling)
                NotificationCenter.default
                    .post(name: UIApplication.willResignActiveNotification, object: nil)
                #expect(stage.reported == [landed])
            }
        }
    }

    @Test("Closed untouched, it reports nothing, even at a time between its steps")
    func closedUntouched() {
        for minutes in [1080, 1082] {
            let stage = Stage(at: minutes)
            defer { stage.window.isHidden = true }
            stage.close()
            #expect(stage.reported.isEmpty)
        }
    }

    @Test("Turned past midnight or noon, the hour turns AM and PM; they turn the hour's half")
    func periods() throws {
        let stage = Stage(at: 23 * 60)
        defer { stage.window.isHidden = true }
        try stage.turn(0, by: 1)
        #expect(try stage.wheel().selectedRow(inComponent: 2) == 0)
        try stage.turn(2, by: 1)
        try stage.turn(0, by: -1)
        #expect(try stage.wheel().selectedRow(inComponent: 2) == 0)
        #expect(stage.reported == [0, 12 * 60, 11 * 60])
    }

    @Test("Its wheels follow the clock: AM and PM last, first in Korean, or none", arguments: [
        ("en_US", 3), ("ko_KR", 3), ("en_GB", 2),
    ])
    func followsTheClock(locale: String, wheels: Int) throws {
        let stage = Stage(at: 1080, locale: locale)
        defer { stage.window.isHidden = true }
        let wheel = try stage.wheel()
        #expect(wheel.numberOfComponents == wheels)
        // The hours go around; AM and PM are two rows.
        #expect((wheel.numberOfRows(inComponent: 0) == 2) == (locale == "ko_KR"))
    }
}

#endif
