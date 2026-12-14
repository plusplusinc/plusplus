// Runs only where UIKit exists, as the suites that host views do.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// The caption line's end words fit beside the lead as it reads while a set is current, "Round 1
/// of 3", never pushed under it by the room "done" keeps, which shows only while they are faded.
@MainActor
@Suite("Caption line's fit")
struct FocusCaptionFitTests {
    private static func focus(word: String, isDone: Bool, side: String? = nil) -> RowFocus {
        RowFocus(
            place: SetPlace(
                word: word,
                number: 1,
                total: 3,
                isDone: isDone,
                locale: Locale(identifier: "en_US"),
            ),
            side: side,
            figures: [.init(number: "10", unit: "reps")],
            spokenFigures: "10 reps",
            after: "then rest 0:05",
        )
    }

    /// `view`'s size at `width` and text size `type`, set in the environment: a trait override on a
    /// host outside a window leaves the text at the default size.
    private static func size(
        _ view: some View,
        width: CGFloat = .infinity,
        type: DynamicTypeSize = .large,
    ) -> CGSize {
        let host = UIHostingController(rootView: view.environment(\.dynamicTypeSize, type))
        return host.sizeThatFits(in: CGSize(width: width, height: .infinity))
    }

    /// The end words as `CaptionEndWords` draws them.
    private static var endWords: some View {
        Text(AttributedString.monoNumbers("then rest 0:05", font: .ppCurrentProgress))
            .font(.ppCurrentProgress)
    }

    /// The narrowest width "then rest 0:05" fits beside the lead at, as it fit before "done".
    private static func tightWidth(_ focus: RowFocus) -> CGFloat {
        let lead = size(ProgressLine(focus: focus, keepsDoneRoom: false)).width
        let end = size(endWords).width
        return ceil(lead + Spacing.md + end) + 1
    }

    @Test("Round 1 of 3: one line beside then rest, with a set current and while resting")
    func round() {
        let current = Self.focus(word: "Round", isDone: false)
        let lineHeight = Self.size(ProgressLine(focus: current)).height
        let width = Self.tightWidth(current)
        // "done"'s room is real: kept laid out, the lead is wider than it reads with the ends.
        let withDone = Self.size(ProgressLine(focus: current)).width
        let without = Self.size(ProgressLine(focus: current, keepsDoneRoom: false)).width
        #expect(withDone > without)
        for isDone in [false, true] {
            let caption = FocusCaption(
                focus: Self.focus(word: "Round", isDone: isDone),
                isResting: isDone,
            )
            #expect(Self.size(caption, width: width).height == lineHeight, "done \(isDone)")
        }
    }

    @Test("At AX5, done's own line is then rest's first, and no blank line is kept for it")
    func largestSize() {
        let current = Self.focus(word: "Set", isDone: false)
        let bare = ProgressLine(focus: current, keepsDoneRoom: false)
        // As narrow as the lead without "done", so "done" needs a line of its own.
        let width = ceil(Self.size(bare, type: .accessibility5).width)
        let lead = Self.size(bare, width: width, type: .accessibility5)
        let resting = Self.focus(word: "Set", isDone: true)
        let withDone = Self.size(ProgressLine(focus: resting), width: width, type: .accessibility5)
        #expect(withDone.height > lead.height)
        let end = Self.size(Self.endWords, width: width, type: .accessibility5)
        #expect(end.height > 0)
        for isDone in [false, true] {
            let caption = FocusCaption(
                focus: Self.focus(word: "Set", isDone: isDone),
                isResting: isDone,
            )
            let height = Self.size(caption, width: width, type: .accessibility5).height
            #expect(height == lead.height + end.height, "done \(isDone)")
        }
        // With no rest after the set, nothing follows "of 3": the line is the lead alone.
        var noRest = current
        noRest.after = nil
        let caption = FocusCaption(focus: noRest, isResting: false)
        #expect(Self.size(caption, width: width, type: .accessibility5).height == lead.height)
    }

    /// Not only at the accessibility sizes: "done" on a row of its own shares it with the end
    /// words wherever the column is too narrow for it beside "of 3", so it fades as it does
    /// beside a side, by where the flow put it, not by the text size (`ProgressLine`).
    @Test("At the largest standard size, in a narrow column, done's own row is then rest's first")
    func narrowColumn() {
        let type = DynamicTypeSize.xxxLarge
        let current = Self.focus(word: "Set", isDone: false)
        let bare = ProgressLine(focus: current, keepsDoneRoom: false)
        // As narrow as the lead without "done": "Round 10 of 12 done" is about 247 pt at this
        // size, wider than the caption column on a 375 pt phone.
        let width = ceil(Self.size(bare, type: type).width)
        let lead = Self.size(bare, width: width, type: type)
        let withDone = Self.size(ProgressLine(focus: current), width: width, type: type)
        #expect(withDone.height > lead.height)
        let end = Self.size(Self.endWords, width: width, type: type)
        for isDone in [false, true] {
            let caption = FocusCaption(
                focus: Self.focus(word: "Set", isDone: isDone),
                isResting: isDone,
            )
            let height = Self.size(caption, width: width, type: type).height
            #expect(height == lead.height + end.height, "done \(isDone)")
        }
    }

    @Test("Set 1 of 3 · Right: one line beside then rest, as before done")
    func sided() {
        let current = Self.focus(word: "Set", isDone: false, side: "Right")
        let lineHeight = Self.size(ProgressLine(focus: current)).height
        let width = Self.tightWidth(current)
        for isDone in [false, true] {
            let caption = FocusCaption(
                focus: Self.focus(word: "Set", isDone: isDone, side: "Right"),
                isResting: isDone,
            )
            #expect(Self.size(caption, width: width).height == lineHeight, "done \(isDone)")
        }
    }
}

#endif
