// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// A finished workout's page in a hosted window, its chart found by the pixels at its trailing
/// edge, where its numbers are and nothing else of the page is.
@MainActor
@Suite("A finished workout's page as it scrolls")
struct ExerciseScrollTests {
    final class Page {
        /// How often a row has been worked out.
        @ObservationIgnored var rowBodies = 0
    }

    private static let names = (1 ... 20).map { "Exercise \($0)" }

    private struct Row: View {
        let name: String
        let page: Page

        var body: some View {
            page.rowBodies += 1
            return ExerciseRow(name: name, figures: "3 × 5", spoken: name) { }
        }
    }

    private struct Host: View {
        let page: Page

        var body: some View {
            ExerciseScroll(.sample(ExerciseScrollTests.names)) {
                // A whole number of points, so the chart is on the same pixels held or not.
                Color.clear.frame(height: 160)
            } rows: {
                VStack(spacing: Spacing.sm) {
                    ForEach(ExerciseScrollTests.names, id: \.self) { Row(name: $0, page: page) }
                }
            }
            .background(Color.pp(.background))
            // The line is there whole, not as it starts.
            .transaction { $0.disablesAnimations = true }
        }
    }

    /// Where the chart's first number or word is, in pixels down the window, and which rows of
    /// pixels from there down have any; and all the chart's pixels across those rows.
    private struct Chart: Equatable {
        var top: Int
        var rows: [Bool]
        var pixels: [[UInt8]]
    }

    /// The chart's words and numbers' height, short of its foot.
    private static let read = 110

    private func chart(in window: UIWindow) throws -> Chart {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let size = window.bounds.size
        let image = UIGraphicsImageRenderer(size: size, format: format).image {
            window.layer.render(in: $0.cgContext)
        }
        let (width, height) = (Int(size.width), Int(size.height))
        var pixels = [UInt8](repeating: 0, count: width * height)
        let context = try #require(CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue,
        ))
        try context.draw(#require(image.cgImage), in: CGRect(origin: .zero, size: size))
        let rows = (0 ..< height).map { row in
            let strip = pixels[(row * width + width - 38) ..< (row * width + width - 17)]
            return strip.max().map { Int($0) - Int(strip.min() ?? 0) > 40 } ?? false
        }
        let top = try #require(rows.firstIndex(of: true), "No chart drawn")
        return Chart(
            top: top,
            rows: Array(rows[top...].prefix(Self.read)),
            pixels: (top ..< top + Self.read).map {
                Array(pixels[($0 * width) ..< (($0 + 1) * width)])
            },
        )
    }

    @Test("The chart is the same to the pixel at rest, on the way up, and held")
    func chartNeverChanges() throws {
        let page = Page()
        let window = UIWindow.sceneless(
            hosting: UIHostingController(rootView: Host(page: page)),
            at: .large,
        )
        window.overrideUserInterfaceStyle = .dark
        window.settle()
        let scroll = try #require(window.firstScrollView, "No scroll view hosted")
        let inset = scroll.adjustedContentInset.top
        func chart(at y: CGFloat) throws -> Chart {
            scroll.contentOffset.y = y - inset
            window.settle()
            return try self.chart(in: window)
        }
        let rest = try chart(at: 0)
        #expect(rest.rows.contains(false), "Read as solid")
        let rising = try chart(at: 40)
        #expect(rising.top == rest.top - 40)
        #expect(rising.pixels == rest.pixels)

        let held = try chart(at: 300)
        #expect(held.pixels == rest.pixels)
        #expect(held.top < rest.top - 40)
        let bodies = page.rowBodies
        for y in stride(from: CGFloat(310), through: 400, by: 10) {
            #expect(try chart(at: y) == held, "Scrolled to \(y)")
        }
        #expect(page.rowBodies == bodies, "A scroll works no row out again")
        let past = scroll.contentSize.height + 200
        #expect(try chart(at: past) == held, "Pulled past the page's end")
        #expect(try chart(at: 0) == rest)
    }
}

#endif
