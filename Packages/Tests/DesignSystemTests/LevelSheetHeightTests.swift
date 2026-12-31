// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// The Level sheet hosted at the height it asks the system for, since the system sheet itself
/// shows only in the running app.
@MainActor
@Suite("Level sheet height")
struct LevelSheetHeightTests {
    @Test("At the default size it is as tall as its controls, whatever is chosen")
    func fitsControls() throws {
        let sheet = Sheet(at: .large)
        defer { sheet.window.isHidden = true }
        let height = try #require(sheet.fittedHeight(), "Its controls are off its height")
        #expect(height < 874 / 2, "The sheet asks for \(height) pt, no less than half height")
        for range in [3 ... 5, 4 ... 4] {
            sheet.model.range = range
            sheet.window.settle()
            #expect(sheet.fittedHeight() == height)
        }
    }

    @Test("It follows a live change of text size, as tall as its controls at AX5")
    func followsTextSize() throws {
        let sheet = Sheet(at: .large)
        defer { sheet.window.isHidden = true }
        let height = try #require(sheet.fittedHeight(), "Its controls are off its height")
        sheet.window.traitOverrides.preferredContentSizeCategory
            = .accessibilityExtraExtraExtraLarge
        #expect(sheet.fittedHeight(over: height) != nil, "It didn't grow to its controls")
    }

    @MainActor
    private final class Sheet {
        /// The home indicator's, which the system hands a sheet as a bottom safe area.
        static let room: CGFloat = 34

        let model = Model()
        let host: UIHostingController<Hosted>
        let window: UIWindow

        init(at category: UIContentSizeCategory) {
            host = UIHostingController(rootView: Hosted(model: model))
            host.additionalSafeAreaInsets.bottom = Self.room
            window = .sceneless(hosting: host, at: category)
            // Off the screen's bottom edge, whose own room would be in the safe area until then.
            window.frame.size.height /= 2
        }

        /// The height it asks for, given it as the system does, once its controls just fill that;
        /// nil if they don't within a second.
        func fittedHeight(over least: CGFloat = 0) -> CGFloat? {
            let limit = Date.now.addingTimeInterval(1)
            while Date.now < limit {
                window.settle()
                guard let height = model.height, height > least else { continue }
                // The height is inside the safe area, which here has the status bar's room too.
                let insets = host.view.safeAreaInsets
                window.frame.size.height = height + insets.top + insets.bottom
                window.settle()
                if model.height == height, let overflow, abs(overflow) <= 1 { return height }
            }
            return nil
        }

        /// How much taller its content is than its room.
        private var overflow: CGFloat? {
            window.firstScrollView.map { scroll in
                scroll.contentSize.height + scroll.adjustedContentInset.top
                    + scroll.adjustedContentInset.bottom - scroll.bounds.height
            }
        }
    }

    @Observable
    final class Model {
        var range = 1 ... 5
        var height: CGFloat?
    }

    private struct Hosted: View {
        @Bindable var model: Model

        var body: some View {
            LevelSheet(
                shortcuts: ["Easier", "Same", "Harder"],
                spokenShortcuts: ["Easier, 1", "Same, 2", "Harder, 3 to 5"],
                lit: model.range == 3 ... 5 ? 2 : nil,
                scale: 1 ... 5,
                range: $model.range,
                marked: 2,
                onShortcut: { _ in },
                onDone: { },
            )
            .onPreferenceChange(FittedHeight.self) { model.height = $0 }
        }
    }
}
#endif
