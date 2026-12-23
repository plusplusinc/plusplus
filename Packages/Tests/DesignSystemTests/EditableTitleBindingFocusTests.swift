// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// The caller's binding starts and ends an edit (a tap below a short title, a touch outside an
/// edited one), and the field takes or gives up focus only once SwiftUI's update has ended,
/// as `TitleTextView.Coordinator.followFocus(of:)` says why. The dependency cycle a change
/// inside it logs does not reach a test, so this checks where the focus changes instead.
@MainActor
@Suite("Editable title follows its binding's focus after SwiftUI's update")
struct EditableTitleBindingFocusTests {
    @Observable
    final class Model {
        var name = "Leg"
        var isEditing = false
    }

    private struct Host: View {
        let model: Model

        var body: some View {
            @Bindable var model = model
            EditableTitle(
                text: $model.name,
                isEditing: $model.isEditing,
                placeholder: "New workout",
                accessibilityLabel: "Workout name",
                accessibilityHint: "Renames the workout.",
            )
            .frame(width: 370)
        }
    }

    /// A title in a window, with its field.
    private final class Screen {
        let model = Model()
        let window: UIWindow
        let field: TitleFieldView

        init() throws {
            let host = UIHostingController(rootView: Host(model: model))
            host.safeAreaRegions = []
            window = .sceneless(hosting: host, at: .large)
            window.settle()
            func field(in view: UIView) -> TitleFieldView? {
                view as? TitleFieldView ?? view.subviews.lazy.compactMap(field(in:)).first
            }
            self.field = try #require(field(in: host.view))
        }

        isolated deinit {
            window.isHidden = true
        }

        /// Runs SwiftUI's update and nothing after it: what it queued on the main queue runs
        /// only once the test's turn on it ends (`nextTurn()`).
        func update() {
            window.rootViewController?.view.setNeedsLayout()
            window.rootViewController?.view.layoutIfNeeded()
        }

        /// Lets what the update queued on the main queue run.
        func nextTurn() async {
            await withCheckedContinuation { done in
                DispatchQueue.main.async { done.resume() }
            }
        }
    }

    /// Where each focus change of the field happened: inside SwiftUI's update or after it.
    private final class Changes {
        var insideUpdate = false
        var seen: [(change: String, insideUpdate: Bool)] = []
    }

    @Test("Setting the binding moves focus after SwiftUI's update, never inside it")
    func focusFollowsBindingAfterUpdate() async throws {
        let screen = try Screen()
        let field = screen.field

        let changes = Changes()
        let center = NotificationCenter.default
        let observers = [
            (UITextView.textDidBeginEditingNotification, "began"),
            (UITextView.textDidEndEditingNotification, "ended"),
        ].map { name, change in
            center.addObserver(forName: name, object: field, queue: nil) { _ in
                MainActor.assumeIsolated {
                    changes.seen.append((change, changes.insideUpdate))
                }
            }
        }
        defer { observers.forEach(center.removeObserver) }

        // Sets the binding, then runs SwiftUI's update for it, marked, and lets what follows run.
        func set(_ isEditing: Bool) async {
            screen.model.isEditing = isEditing
            changes.insideUpdate = true
            screen.update()
            // The update did run in the marked span: the field took the look the binding asks
            // for. Without this, an update moved after the span would pass with nothing checked.
            #expect(field.isEditingLook == isEditing, "SwiftUI's update ran outside the span")
            changes.insideUpdate = false
            await screen.nextTurn()
            screen.window.settle()
        }

        await set(true)
        #expect(field.isFirstResponder, "Setting the binding to true did not focus the field")
        await set(false)
        #expect(!field.isFirstResponder, "Setting the binding to false kept the field focused")
        #expect(changes.seen.map(\.change) == ["began", "ended"])
        for change in changes.seen {
            #expect(!change.insideUpdate, "Focus \(change.change) inside SwiftUI's update")
        }
    }

    @Test("A key typed between the caller ending the edit and the field giving up focus is saved")
    func keyAfterTheEndIsSaved() async throws {
        let screen = try Screen()
        let field = screen.field
        try #require(field.becomeFirstResponder())
        screen.window.settle()

        screen.model.isEditing = false
        screen.update()
        try #require(field.isFirstResponder, "The field gave up focus before the key")
        field.insertText("s")
        await screen.nextTurn()
        screen.window.settle()

        try #require(!field.isFirstResponder, "The edit didn't end")
        try #require(field.text == "Legs", "The title doesn't show the key")
        #expect(screen.model.name == "Legs", "The title shows a key the name doesn't hold")
    }
}

#endif
