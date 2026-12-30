#if canImport(UIKit) && !os(watchOS)
import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// A finished workout's name is a `Text` and the workout's own is a text view, and one takes the
/// other's place as the page turns. A snapshot of either can't see the two disagree.
@MainActor
@Suite("A name wraps alike on a finished workout and on the workout")
struct TitleWrapTests {
    @Test(
        "Its widest line is the same width in both",
        arguments: [
            "Upper body push and pull",
            "Full body with shoulder warm-up",
            "Don\u{2019}t feel like an old man yet",
        ],
        [343.0, 370.0],
    )
    func wraps(name: String, width: Double) throws {
        let edited = UIHostingController(rootView: EditableTitleContent(
            draft: .constant(name),
            placeholder: "New workout",
            shownPlaceholder: "New workout",
            isEditing: false,
            blinks: false,
            accessibilityLabel: "Workout name",
            accessibilityHint: "Renames the workout.",
        ).frame(width: width))
        let window = UIWindow.sceneless(hosting: edited, at: .extraLarge)
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        let field = try #require(Self.field(in: edited.view))

        let finished = UIHostingController(
            rootView: Text(name).ppScreenTitleFont()
                .fixedSize(horizontal: false, vertical: true)
                .dynamicTypeSize(.xLarge),
        )

        let offered = CGSize(width: width, height: .greatestFiniteMagnitude)
        let line = finished.sizeThatFits(in: offered).width
        // A line's width is rounded up to a point or a pixel; a word is far wider.
        #expect(abs(field.sizeThatFits(offered).width - line) < 2)
    }

    private static func field(in view: UIView) -> UITextView? {
        (view as? UITextView) ?? view.subviews.lazy.compactMap(field(in:)).first
    }
}
#endif
