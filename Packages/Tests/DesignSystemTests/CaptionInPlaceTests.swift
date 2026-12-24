// Runs only where UIKit exists, as the suites that host views do.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// While a list crossfades into a rest, its copy going out and its copy coming in draw the same
/// caption line, the one the screen has now, so no frame of the crossfade has two words over
/// each other on it.
@MainActor
@Suite("Caption line in a crossfade")
struct CaptionInPlaceTests {
    private static func focus(isDone: Bool) -> RowFocus {
        RowFocus(
            place: SetPlace(
                word: "Set",
                number: 1,
                total: 3,
                isDone: isDone,
                locale: Locale(identifier: "en_US"),
            ),
            side: "Right",
            figures: [.init(number: "10", unit: "reps")],
            spokenFigures: "10 reps",
            after: .init(label: "next", "rest 0:05"),
        )
    }

    /// Where `caption` draws, with `now` as the line the screen has.
    private static func drawn(
        _ caption: FocusCaption,
        now: CaptionInPlace?,
    ) throws -> [[Int]] {
        let view = caption.frame(width: 320).environment(\.captionInPlace, now)
        let coverage = try Coverage(of: view, at: .large)
        return [coverage.coveredColumns(), coverage.coveredRows()]
    }

    @Test("A rest's start: the copy going out draws done where the copy coming in does")
    func restStart() throws {
        let going = FocusCaption(focus: Self.focus(isDone: false), isResting: false)
        let coming = FocusCaption(focus: Self.focus(isDone: true), isResting: true)
        // On their own the two differ, "· Right" over "next rest 0:05" against "done".
        #expect(try Self.drawn(going, now: nil) != Self.drawn(coming, now: nil))
        var now = CaptionInPlace(focus: Self.focus(isDone: true), setRest: nil)
        now.isResting = true
        let line = try Self.drawn(coming, now: now)
        #expect(line.allSatisfy { !$0.isEmpty })
        #expect(try Self.drawn(going, now: now) == line)
        #expect(try Self.drawn(coming, now: nil) == line)
    }
}

#endif
