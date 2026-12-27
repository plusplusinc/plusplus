// Runs only where UIKit exists, alongside the snapshot helper it tests.
#if canImport(UIKit) && !os(watchOS)

import Testing
import UIKit

/// What `assertThemedSnapshots` passes without SnapshotTesting's own comparison: wrong here, every
/// snapshot would pass whatever it drew.
@Suite("Snapshot bytes")
struct SnapshotBytesTests {
    /// White, with one pixel of `gray` at its bottom right.
    private static func image(height: CGFloat = 40, gray: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let size = CGSize(width: 30, height: height)
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor(white: gray, alpha: 1).setFill()
            context.fill(CGRect(x: size.width - 1, y: size.height - 1, width: 1, height: 1))
        }
    }

    @Test("An image equals itself read back from a PNG, and none a level or a row away from it")
    func equalOnlyToTheSamePixels() throws {
        let image = Self.image(gray: 0.5)
        let png = try #require(image.pngData())
        let reference = try #require(UIImage(data: png))
        #expect(haveEqualBytes(reference, image))
        #expect(!haveEqualBytes(reference, Self.image(gray: 0.5 + 1 / 255)))
        #expect(!haveEqualBytes(reference, Self.image(height: 41, gray: 0.5)))
    }
}

#endif
