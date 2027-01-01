// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// Where VoiceOver and XCTest find a row's label. An element with no shape of its own takes in
/// everything laid out in it, past its bounds too: the place `DetailLine` keeps for a weight, a
/// line under the sets at the accessibility sizes, stood the element a line into the next row,
/// and XCTest's tap, near the element's bottom, landed under the row.
@MainActor
@Suite("Row label's accessibility")
struct RowLabelAccessibilityTests {
    @Test("A row's element ends where the row does, with a weight and with none", arguments: [
        DynamicTypeSize.large, .accessibility5,
    ], [["1m per side"], ["3 × 10 reps", "50 lb"]])
    func elementEndsWithTheRow(size: DynamicTypeSize, detail: [String]) throws {
        let width: CGFloat = 266
        let label = RowLabel(title: "Push-up", subject: "push-up", detail: detail)
            .frame(width: width)
            .dynamicTypeSize(size)
        let height = UIHostingController(rootView: label)
            .sizeThatFits(in: CGSize(width: width, height: 2000)).height
        let nodes = try AccessibilityTree.nodes(of: label)
        let element = try #require(nodes
            .first { $0.accessibilityLabel?.hasPrefix("Push-up,") == true })
        #expect(abs(element.accessibilityFrame.height - height) < 1)
    }
}

#endif
