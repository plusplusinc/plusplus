// Runs only where UIKit exists, as the suites that use it do.
#if os(iOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// Where a list over a bar rests: the newest row just over the bar, whatever changed under it.
/// How it moves with the keyboard is the keyboard's own animation, which only the running app
/// shows.
@Suite("List on the keyboard")
struct ListOnKeyboardTests {
    @MainActor @Observable
    final class Content {
        var rows: Int
        var barHeight: CGFloat = 60

        init(rows: Int) {
            self.rows = rows
        }
    }

    private struct Screen: View {
        let content: Content

        var body: some View {
            ListOnKeyboard {
                VStack(spacing: 0) {
                    ForEach(0 ..< content.rows, id: \.self) { row in
                        Text(verbatim: "Row \(row)").frame(maxWidth: .infinity).frame(height: 44)
                    }
                }
            } bar: {
                Color.clear.frame(height: content.barHeight)
            }
            .ignoresSafeArea()
        }
    }

    /// Runs `body` on the list's scroll view, in a window.
    private func onScreen(
        _ content: Content,
        _ body: (UIWindow, UIScrollView) throws -> Void,
    ) throws {
        let window = UIWindow.sceneless(
            hosting: UIHostingController(rootView: Screen(content: content)),
            at: .large,
        )
        defer { window.isHidden = true }
        window.settle()
        try body(window, #require(window.scrollView))
    }

    /// How far the list's end is under the top of the bar; 0 is on it.
    private func gap(_ scroll: UIScrollView) -> CGFloat {
        scroll.contentSize.height - scroll.contentOffset.y
            - (scroll.bounds.height - scroll.contentInset.bottom)
    }

    @Test("It opens at its end, and stays there as the bar grows and as a row is added")
    func staysAtItsEnd() throws {
        let content = Content(rows: 40)
        try onScreen(content) { window, scroll in
            let height = scroll.contentSize.height
            #expect(height > window.bounds.height)
            #expect(abs(gap(scroll)) < 1, "It opened off its end")
            let room = scroll.contentInset.bottom

            content.barHeight = 140
            window.settle()
            #expect(scroll.contentInset.bottom > room, "The bar took no more room")
            #expect(abs(gap(scroll)) < 1, "The bar covered the last row as it grew")

            content.rows = 41
            window.settle()
            #expect(scroll.contentSize.height > height)
            #expect(abs(gap(scroll)) < 1, "The row added is not over the bar")
        }
    }

    @Test("Scrolled off its end, a row added brings it back there")
    func aRowBringsItBack() throws {
        let content = Content(rows: 40)
        try onScreen(content) { window, scroll in
            scroll.contentOffset.y = 100
            content.rows = 41
            window.settle()
            #expect(abs(gap(scroll)) < 1)
        }
    }

    /// VoiceOver scrolls with no finger on the list. Read minutes later or while typing, an old
    /// comment then gave way to the newest.
    @Test("Scrolled off its end with no finger on it, it stays there as the bar grows")
    func staysWhereVoiceOverLeftIt() throws {
        let content = Content(rows: 40)
        try onScreen(content) { window, scroll in
            scroll.contentOffset.y = 100
            content.barHeight = 140
            window.settle()
            #expect(scroll.contentOffset.y == 100)
        }
    }

    /// Through the comments' own page; spaces and blank lines are nothing to send.
    @Test("VoiceOver always finds the comments' Send, dimmed while there is nothing to send")
    func sendIsDimmedWithoutWords() throws {
        let draft = Draft()
        let window = UIWindow.sceneless(
            hosting: UIHostingController(rootView: Writing(draft: draft)),
            at: .large,
        )
        defer { window.isHidden = true }
        try AccessibilityTree.whileOn {
            for (words, isOn) in [("", false), ("Slow", true), ("", false), ("  \n", false)] {
                draft.words = words
                window.settle()
                // The field is hosted apart from the screen, under a view of its own.
                let send = try #require(
                    window.allViews.flatMap(AccessibilityTree.leaves(under:))
                        .first { $0.accessibilityLabel == "Send" },
                )
                #expect(send.accessibilityTraits.contains(.notEnabled) == !isOn, "\(words)")
            }
        }
    }

    @MainActor @Observable
    final class Draft {
        var words = ""
    }

    private struct Writing: View {
        @Bindable var draft: Draft

        var body: some View {
            CommentsPage([], draft: $draft.words, onSend: { }, onDelete: { _ in })
        }
    }

    /// The field, once grown for a larger text size, stayed as tall back at the smaller one.
    @Test("At a text size changed while it shows, the list and bar are as tall as opened at it")
    func followsTheTextSize() throws {
        func window(at size: UIContentSizeCategory) -> UIWindow {
            .sceneless(
                hosting: UIHostingController(rootView: ListOnKeyboard {
                    Text(verbatim: "Felt easy at 25")
                } bar: {
                    CommentField(text: .constant("Slow")) { }
                }.ignoresSafeArea()),
                at: size,
            )
        }
        func heights(_ window: UIWindow) throws -> [CGFloat] {
            window.settle()
            let scroll = try #require(window.scrollView)
            return [scroll.contentSize.height, scroll.contentInset.bottom]
        }
        let changed = window(at: .large)
        defer { changed.isHidden = true }
        for size in [UIContentSizeCategory.accessibilityExtraLarge, .extraLarge] {
            _ = try heights(changed)
            changed.traitOverrides.preferredContentSizeCategory = size
            let opened = window(at: size)
            defer { opened.isHidden = true }
            let (now, asOpened) = try (heights(changed), heights(opened))
            #expect(now == asOpened, "\(size.rawValue): \(now), \(asOpened)")
        }
    }

    @Test("Shorter than its room, it starts at the top")
    func shortStartsAtTheTop() throws {
        let content = Content(rows: 1)
        try onScreen(content) { window, scroll in
            #expect(scroll.contentOffset.y == -scroll.contentInset.top)
            content.rows = 2
            window.settle()
            #expect(scroll.contentOffset.y == -scroll.contentInset.top)
        }
    }
}

extension UIView {
    /// This view and every one under it, depth first.
    fileprivate var allViews: [UIView] {
        [self] + subviews.flatMap(\.allViews)
    }

    fileprivate var scrollView: UIScrollView? {
        allViews.lazy.compactMap { $0 as? UIScrollView }.first
    }
}

#endif
