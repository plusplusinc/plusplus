// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// An exercise's Comments card in its sheet, and the comments in the page it opens. That
/// page's field is a text field on the keyboard, which a snapshot can't show: the UI test
/// (`aCommentIsSent`) holds it, and `ListOnKeyboardTests` where the list rests.
@Suite("Comments")
struct CommentsSnapshotTests {
    private static let width: CGFloat = 390
    private static let written = [
        WrittenComment(id: UUID(), when: "Dec 17, 2025", words: "Felt easy at 25"),
        WrittenComment(
            id: UUID(),
            when: "Dec 24",
            words: "Left shoulder pinched on the last set, so I dropped to 20 and it went away",
        ),
        WrittenComment(
            id: UUID(),
            when: "Now",
            words: """
            Elbows tucked the whole way, no pinch

            30 next week if the first set moves fast
            """,
        ),
    ]

    private func sheet(_ comments: [WrittenComment]...) -> some View {
        VStack(spacing: Spacing.sm) {
            ForEach(comments.indices, id: \.self) {
                CommentsCard(count: comments[$0].count, newest: comments[$0].last) { }
            }
        }
        .padding(Spacing.md)
        .background(Color.pp(.background))
    }

    @Test("No comments: the cues' own row, the label and Add")
    func empty() {
        assertThemedSnapshots(of: sheet([]), width: Self.width, includingLight: true)
    }

    @Test("With one, and with more: how many, over the newest one whole")
    func some() {
        assertThemedSnapshots(
            of: sheet(Array(Self.written.prefix(1)), Self.written),
            width: Self.width,
            includingLight: true,
        )
    }

    @Test("The list: each one's time over its words, the newest at the bottom")
    func list() {
        assertThemedSnapshots(
            of: CommentList(comments: Self.written) { _ in }
                .background(Color.pp(.background)),
            width: Self.width,
            includingLight: true,
        )
    }

    @Test("Send: gray with nothing to send, the primary key's colors with words")
    func send() {
        assertThemedSnapshots(
            of: HStack(spacing: 0) {
                SendButton(hasWords: false) { }
                SendButton(hasWords: true) { }
            }
            .background(Color.pp(.surface)),
            width: Self.width,
            includingLight: true,
        )
    }
}

#endif
