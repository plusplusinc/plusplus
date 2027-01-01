// Runs only where UIKit exists, as the suites that use it do.
#if os(iOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// Cues typed faster than the screen redraws, as dictation and a paste send them.
@Suite("Cues page")
struct CuesPageTests {
    /// Pushes the page as the exercise's sheet does.
    private struct Sheet: View {
        let draft: CuesDraft
        @State private var isOpen = true

        var body: some View {
            NavigationStack {
                Color.clear.navigationDestination(isPresented: $isOpen) { CuesPage(draft) }
            }
        }
    }

    @Test("Letters that come in a burst are all kept", arguments: [0, 1, 2, 3])
    func keepsABurst(passesBetween: Int) throws {
        let draft = CuesDraft("")
        let window = UIWindow.sceneless(
            hosting: UIHostingController(rootView: Sheet(draft: draft)),
            at: .large,
        )
        defer { window.isHidden = true }
        window.settle()
        let editor = try #require(window.views(of: UITextView.self).first)
        editor.becomeFirstResponder()
        let cue = "Squeeze the glutes at the top"
        for letter in cue {
            editor.insertText(String(letter))
            for _ in 0 ..< passesBetween {
                RunLoop.main.run(mode: .default, before: .now)
            }
        }
        window.settle()
        #expect(editor.text == cue)
        #expect(draft.words == cue)
    }
}

#endif
