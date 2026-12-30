// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// A tap below a short title asks for an edit and a touch outside an edited one asks for its end,
/// and the field takes or gives up focus only once SwiftUI's update has ended, as
/// `TitleTextView.Coordinator.moveFocus(of:)` says why. The dependency cycle a change inside it
/// logs does not reach a test, so this checks where the focus changes instead.
@MainActor
@Suite("Editable title moves its focus as asked, after SwiftUI's update")
struct EditableTitleBindingFocusTests {
    @Observable
    final class Model {
        var name = "Leg"
        var edit = TitleEdit()
        /// Changed to draw the title as a new copy, as a crossfading list does.
        var copy = 0
    }

    private struct Host: View {
        let model: Model

        var body: some View {
            @Bindable var model = model
            EditableTitle(
                text: $model.name,
                edit: $model.edit,
                placeholder: "New workout",
                accessibilityLabel: "Workout name",
                accessibilityHint: "Renames the workout.",
            )
            .frame(width: 370)
            .id(model.copy)
            .transition(.opacity)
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
            field = try #require(Self.fields(in: host.view).first)
        }

        /// The fields of every copy of the title on screen.
        var fields: [TitleFieldView] {
            Self.fields(in: window)
        }

        private static func fields(in view: UIView) -> [TitleFieldView] {
            (view as? TitleFieldView).map { [$0] } ?? view.subviews.flatMap(fields(in:))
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

    @Test("Asking for an edit or its end moves focus after SwiftUI's update, never inside it")
    func focusMovesAfterUpdate() async throws {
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

        // Asks, then runs SwiftUI's update for it, marked, and lets what follows run.
        func ask(_ request: (inout TitleEdit) -> Void, focuses: Bool) async {
            request(&screen.model.edit)
            changes.insideUpdate = true
            screen.update()
            changes.insideUpdate = false
            await screen.nextTurn()
            // The update did run in the marked span, as only it queues the change for this turn.
            // Without this, an update moved after the span would pass with nothing checked.
            #expect(field.isFirstResponder == focuses, "The update didn't move the focus")
            screen.window.settle()
        }

        await ask({ $0.begin() }, focuses: true)
        await ask({ $0.end() }, focuses: false)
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

        screen.model.edit.end()
        screen.update()
        try #require(field.isFirstResponder, "The field gave up focus before the key")
        field.insertText("s")
        await screen.nextTurn()
        screen.window.settle()

        try #require(!field.isFirstResponder, "The edit didn't end")
        try #require(field.text == "Legs", "The title doesn't show the key")
        #expect(screen.model.name == "Legs", "The title shows a key the name doesn't hold")
    }

    @Test("An edit goes on in the copy of the title that crossfades in, and ends there when asked")
    func editMovesToTheNewCopy() async throws {
        let screen = try Screen()
        try #require(screen.field.becomeFirstResponder())
        screen.window.settle()

        withAnimation(.linear(duration: 60)) { screen.model.copy += 1 }
        screen.update()
        await screen.nextTurn()
        screen.window.settle()
        try #require(screen.fields.count == 2, "The two copies aren't on screen together")
        let new = try #require(screen.fields.first { $0 !== screen.field })
        #expect(new.isFirstResponder, "The new copy didn't take over the edit")
        #expect(screen.model.edit.isEditing)

        screen.model.edit.end()
        screen.update()
        await screen.nextTurn()
        screen.window.settle()
        #expect(!screen.fields.contains { $0.isFirstResponder }, "A copy kept focus")
        #expect(!screen.model.edit.isEditing)
    }
}

#endif
