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
            )
            .passingEqualBytesFirst(),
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

extension Snapshotting where Format == UIImage {
    /// Passes two images whose pixels are the same bytes before SnapshotTesting compares them,
    /// which nearly every snapshot's are. Its own comparison starts the same way, but fills a
    /// buffer for each image a byte at a time, unoptimized in a Debug build, which took more of a
    /// snapshot's time than reading the pixels did. Images that differ by any byte, or in size, go
    /// on to it, so what passes and what a failure says are the library's.
    fileprivate func passingEqualBytesFirst() -> Self {
        var copy = self
        let library = diffing.diffV2
        copy.diffing.diffV2 = { reference, new in
            haveEqualBytes(reference, new) ? nil : library(reference, new)
        }
        return copy
    }
}

/// Whether two images are the same size and draw the same bytes, as SnapshotTesting draws them:
/// sRGB, 8 bits a component. False when either can't be drawn.
func haveEqualBytes(_ first: UIImage, _ second: UIImage) -> Bool {
    guard let first = first.cgImage, let second = second.cgImage,
          first.width == second.width, first.height == second.height,
          let one = drawn(first), let other = drawn(second),
          let oneBytes = one.data, let otherBytes = other.data
    else { return false }
    return memcmp(oneBytes, otherBytes, one.bytesPerRow * one.height) == 0
}

/// `image` drawn into memory Core Graphics allocates, 4 bytes a pixel with no padding.
private func drawn(_ image: CGImage) -> CGContext? {
    guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
    let context = CGContext(
        data: nil,
        width: image.width,
        height: image.height,
        bitsPerComponent: 8,
        bytesPerRow: image.width * 4,
        space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue,
    )
    context?.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    return context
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
