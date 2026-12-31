// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// What Settings' Appearance row opens to, on a row's fill.
@Suite("Appearance pictures")
struct AppearancePictureSnapshotTests {
    /// Each tiny phone in its own look whatever the page's, Automatic's half of each, the chosen
    /// one outlined, and with Void on, what is dark true black. Light chosen has no Void row. At
    /// AX5 the pictures stack and stop growing, and the names grow.
    @Test("Dark chosen, Automatic with Void on, and Light with no Void to switch")
    func pictures() {
        let options = VStack(spacing: Spacing.sm) {
            options(.dark)
            options(.automatic, isVoid: true)
            options(.light)
        }
        assertThemedSnapshots(of: onSheet(options), width: 390, includingLight: true)
    }

    /// The largest the pictures grow to, still side by side.
    @Test("Three across at the largest size short of the accessibility ones, narrowest phone")
    func narrowest() {
        assertThemedSnapshots(
            of: onSheet(options(.automatic)).dynamicTypeSize(TinyPhone.largest),
            width: 375,
            atLargestSize: false,
        )
    }

    private func options(_ chosen: AppearanceChoice, isVoid: Bool = false) -> some View {
        AppearanceOptions(
            chosen: chosen,
            isVoid: .constant(isVoid),
            offersVoid: chosen != .light,
        ) { _ in }
            .valueRowFill()
    }

    private func onSheet(_ content: some View) -> some View {
        content.padding(Spacing.md).sheetGround()
    }
}

#endif
