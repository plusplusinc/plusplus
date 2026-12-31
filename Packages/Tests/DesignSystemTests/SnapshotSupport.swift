// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SnapshotTesting
import SwiftUI
import Testing
@testable import DesignSystem

/// Snapshots a view as users see it, dark, at the default text size and at the largest
/// accessibility size. Light renders only with
/// `includingLight`, which the token palette passes. A snapshot of
/// colors on a layout another snapshot holds at that size passes `atLargestSize: false`. The
/// test plan pins the language so the system font's line height, which follows the device's
/// preferred languages, is the same everywhere.
///
/// The width is explicit because `.sizeThatFits` proposes zero width and `Text` truncates to
/// nothing, producing a silently wrong reference image. Every pixel must match, perceptually:
/// each may differ by a barely visible amount, so text rasterization differences between
/// machines do not read as design regressions, but none by more. Letting even 1% of pixels
/// differ freely would let the `_` move a cell, or vanish, unseen.
///
/// References live in `__Snapshots__/<TestFile>` at the test target's root, which is where
/// recording writes, including a new suite's first recording. When `__Snapshots__` itself is
/// absent, as on Xcode Cloud's test machines, which have the built products but not the source
/// checkout, the copy bundled into the test target is used.
@MainActor
func assertThemedSnapshots(
    of view: some View,
    width: CGFloat,
    includingLight: Bool = false,
    atLargestSize: Bool = true,
    fileID: StaticString = #fileID,
    file: StaticString = #filePath,
    testName: String = #function,
    line: UInt = #line,
    column: UInt = #column,
) {
    let light = ("light", UITraitCollection { $0.userInterfaceStyle = .light })
    let largest = (
        "xxxl",
        UITraitCollection {
            $0.userInterfaceStyle = .dark
            $0.preferredContentSizeCategory = .accessibilityExtraExtraExtraLarge
        },
    )
    let appearances: [(name: String, traits: UITraitCollection)] = (includingLight ? [light] : []) +
        [("dark", UITraitCollection { $0.userInterfaceStyle = .dark })] +
        (atLargestSize ? [largest] : [])
    let directory = snapshotDirectory(
        forSuite: URL(filePath: "\(file)").deletingPathExtension().lastPathComponent,
    )
    for appearance in appearances {
        let failure = verifySnapshot(
            of: view
                .frame(width: width)
                .fixedSize(horizontal: false, vertical: true),
            as: .image(
                precision: 1,
                perceptualPrecision: 0.98,
                layout: .fixed(width: width, height: 0),
                traits: appearance.traits,
            ),
            named: appearance.name,
            snapshotDirectory: directory,
            fileID: fileID,
            file: file,
            testName: testName,
            line: line,
            column: column,
        )
        if let failure {
            Issue.record(
                Comment(rawValue: failure),
                sourceLocation: SourceLocation(
                    fileID: "\(fileID)", filePath: "\(file)", line: Int(line), column: Int(column),
                ),
            )
        }
    }
}

/// A workout's row on a rail in a snapshot: what the workout screen gives its label, and the rest
/// under it or above it.
struct SnapshotRow: Identifiable {
    let id = UUID()
    let title: String
    let detail: [String]
    var focus: RowFocus?
    var bars: SetProgress?
    var setRest: SlotCount?
    var isDone = false
    var isNextUp = false
    var rest = RestBlock(stage: .none, length: 0)
    var restAbove = RestBlock(stage: .none, length: 0)
}

extension RowLabel {
    init(_ row: SnapshotRow) {
        self.init(
            title: row.title,
            detail: row.detail,
            focus: row.focus,
            bars: row.bars,
            setRest: row.setRest,
            isDone: row.isDone,
            isNextUp: row.isNextUp,
        )
    }
}

/// `rows` on the rail as the workout screen composes it, with room at its end for the floating
/// Add exercise button. A suite whose rail takes more than this, such as a drag or a rest's dot,
/// builds its own `Rail` from `SnapshotRow` and `onSnapshotScreen()`.
///
/// `done` marks the rail's nodes; a row's own `isDone` is its label's. `currentTopSpace` is what
/// the screen puts above the exercise shown with its focus.
func snapshotRail(
    _ rows: [SnapshotRow],
    links: Set<UUID> = [],
    done: Set<UUID> = [],
    current: UUID? = nil,
    isSetHeld: Bool = false,
    currentTopSpace: CGFloat = Spacing.lg,
) -> some View {
    Rail(rows, links: links, current: current, done: done, isSetHeld: isSetHeld) { row in
        LabelWithRest(label: RowLabel(row), rest: row.rest, restAbove: row.restAbove)
            .padding(.top, row.focus == nil ? 0 : currentTopSpace)
            .railRow()
    } end: {
        FloatingButtonRoom()
    }
    .onSnapshotScreen()
}

extension View {
    /// Content as a screen holds it: inset, across the whole width, on the background.
    func onSnapshotScreen() -> some View {
        padding(Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.pp(.background))
    }

    /// Content as a sheet holds it: inset, on the sheet's ground.
    func onSnapshotSheet() -> some View {
        padding(Spacing.md).sheetGround()
    }
}

/// The test target's root in the source tree: this file's folder, which `Package.swift` copies
/// `__Snapshots__` from.
private let targetRoot = URL(filePath: #filePath).deletingLastPathComponent()

/// Where a suite's references are read and recorded. Decided by the shared `__Snapshots__`
/// folder, not the suite's own: a new suite has no folder yet, and its first recording belongs
/// in the source tree, not in the built bundle.
func snapshotDirectory(forSuite name: String, sourceRoot: URL = targetRoot) -> String {
    let inSourceTree = sourceRoot.appending(path: "__Snapshots__")
    let root = FileManager.default.fileExists(atPath: inSourceTree.path(percentEncoded: false))
        ? inSourceTree
        : Bundle.module.url(forResource: "__Snapshots__", withExtension: nil)
    guard let root else {
        let source = sourceRoot.path(percentEncoded: false)
        fatalError("__Snapshots__ is neither in \(source) nor bundled with the tests")
    }
    return root.appending(path: name).path(percentEncoded: false)
}

#endif
