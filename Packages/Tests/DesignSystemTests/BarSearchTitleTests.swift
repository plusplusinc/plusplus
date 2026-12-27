// Runs only where UIKit exists, as the suites that use it do.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// `BarSearch` draws a screen's title in place of the bar's own: on a pushed screen it swaps them,
/// in one update with no motion, as the field starts to open and once it has closed; on a sheet's
/// root, beside its Close, it draws it always, where any other sheet shows the bar's. The copy
/// must draw where and as the bar draws its own, or the swap shows as a jump and the sheets
/// differ. This compares what each drew in the bar's band, so an iOS that draws its inline title
/// in another font, color, or place fails here, not on a phone. The bar's glass, which a layer
/// render leaves out, and the motion around the swap are not compared.
@Suite("Bar search title")
struct BarSearchTitleTests {
    /// A sheet's root, its Close in the bar, as Add exercise; with `searches`, through the search,
    /// else in the bar's own title and leading item, as a sheet with no search.
    private struct Root: View {
        let searches: Bool

        var body: some View {
            NavigationStack {
                if searches {
                    screen.modifier(BarSearch(
                        text: .constant(""),
                        title: "Add exercise",
                        leading: GlassCloseButton("Close") { },
                        onOpen: { },
                    ))
                } else {
                    screen.toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            GlassCloseButton("Close") { }
                        }
                        .sharedBackgroundVisibility(.hidden)
                    }
                }
            }
        }

        private var screen: some View {
            Color.pp(.background)
                .ignoresSafeArea()
                .navigationTitle("Add exercise")
                .navigationBarTitleDisplayMode(.inline)
        }
    }

    /// A pushed screen, the system's back button in the bar, as Equipment.
    private struct Pushed: View {
        let spanning: Bool

        var body: some View {
            NavigationStack(path: .constant([1])) {
                Color.pp(.background)
                    .ignoresSafeArea()
                    .navigationTitle("Customize")
                    .navigationDestination(for: Int.self) { _ in
                        Color.pp(.background)
                            .ignoresSafeArea()
                            .navigationTitle("Equipment")
                            .navigationBarTitleDisplayMode(.inline)
                            .modifier(BarSearch(
                                text: .constant(""),
                                title: "Equipment",
                                leading: EmptyView(),
                                onOpen: { },
                                leadingRoom: Touch.minimum + Spacing.sm,
                                phaseByHost: nil,
                                onSubmit: { },
                                startingAt: spanning ? .closing : .closed,
                            ))
                    }
            }
        }
    }

    @Test(
        "A sheet root's drawn title and Close land where the bar draws its own, dark and light",
        arguments: [UIUserInterfaceStyle.dark, .light],
    )
    func rootCopiesMatchTheBar(style: UIUserInterfaceStyle) throws {
        let bar = try Self.band(of: Root(searches: false), style: style)
        let drawn = try Self.band(of: Root(searches: true), style: style)
        try Self.expectSame(bar, drawn, style: style)
    }

    @Test(
        "A pushed screen's drawn title lands on the bar's own, beside its back button",
        arguments: [UIUserInterfaceStyle.dark, .light],
    )
    func pushedCopyMatchesTheBar(style: UIUserInterfaceStyle) throws {
        let rest = try Self.band(of: Pushed(spanning: false), style: style)
        let spanning = try Self.band(of: Pushed(spanning: true), style: style)
        try Self.expectSame(rest, spanning, style: style)
    }

    /// The bar's band, from the window's top through the bar, as 8-bit RGBA at 3 pixels a point.
    private static func band(of root: some View, style: UIUserInterfaceStyle) throws -> Band {
        let host = UIHostingController(rootView: root)
        host.overrideUserInterfaceStyle = style
        let window = UIWindow.sceneless(hosting: host, at: .large)
        defer { window.isHidden = true }
        window.settle()
        let bar = try #require(Self.navigationBar(in: host.view), "No navigation bar was drawn")
        let bounds = bar.convert(bar.bounds, to: host.view).integral
        let format = UIGraphicsImageRendererFormat()
        format.scale = CGFloat(Band.scale)
        format.opaque = true
        // The window has no scene, so it is never on a screen for `drawHierarchy` to copy; its
        // layers render all the same.
        let image = UIGraphicsImageRenderer(bounds: bounds, format: format).image {
            host.view.layer.render(in: $0.cgContext)
        }
        return try Band(image)
    }

    private static func navigationBar(in view: UIView) -> UINavigationBar? {
        if let bar = view as? UINavigationBar, !bar.isHidden {
            return bar
        }
        return view.subviews.lazy.compactMap { navigationBar(in: $0) }.first
    }

    /// The leading button's quarter and the title's middle half draw the same ink in both: in
    /// the same place, as much of it, in the same color. Edges are not compared pixel by pixel:
    /// the bar composites its own with antialiasing a few levels apart from the copies'.
    private static func expectSame(
        _ rest: Band,
        _ spanning: Band,
        style: UIUserInterfaceStyle,
    ) throws {
        try #require(rest.width == spanning.width && rest.height == spanning.height)
        let regions = [
            ("leading button", 0 ..< rest.width / 4),
            ("title", rest.width / 4 ..< rest.width * 3 / 4),
        ]
        for (name, columns) in regions {
            let bar = rest.ink(in: columns)
            let copy = spanning.ink(in: columns)
            let label = "\(name), \(style == .dark ? "dark" : "light")"
            // A pushed screen has no leading button of the search's; its back button is the bar's.
            guard bar.mass > 0 || copy.mass > 0 else { continue }
            #expect(bar.mass > 0 && copy.mass > 0, "Only one drew the \(label)")
            // A pixel at 3 pixels a point is a third of a point; a moved title moves by more.
            #expect(abs(bar.x - copy.x) < 0.5, "The \(label) moved across: \(bar.x) to \(copy.x)")
            #expect(abs(bar.y - copy.y) < 0.5, "The \(label) moved down: \(bar.y) to \(copy.y)")
            // Another weight or size changes how much ink there is; the edges only a little.
            #expect(
                abs(bar.mass - copy.mass) / bar.mass < 0.08,
                "The \(label) drew \(copy.mass / bar.mass) as much ink",
            )
            #expect(
                bar.core == copy.core,
                "The \(label) is \(bar.core) in the bar, \(copy.core) drawn",
            )
        }
    }

    private struct Unrendered: Error { }

    private struct Band {
        static let scale = 3
        let width: Int
        let height: Int
        let bytes: [UInt8]

        init(_ image: UIImage) throws {
            guard let cgImage = image.cgImage else { throw Unrendered() }
            let (wide, high) = (cgImage.width, cgImage.height)
            var bytes = [UInt8](repeating: 0, count: wide * high * 4)
            bytes.withUnsafeMutableBytes { raw in
                let context = CGContext(
                    data: raw.baseAddress,
                    width: wide,
                    height: high,
                    bitsPerComponent: 8,
                    bytesPerRow: wide * 4,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue,
                )
                context?.draw(cgImage, in: CGRect(x: 0, y: 0, width: wide, height: high))
            }
            (width, height) = (wide, high)
            self.bytes = bytes
        }

        /// What is drawn over the ground, the band's first pixel, in `columns`: its center,
        /// weighted by how far each pixel is from the ground, that weight's sum, and the color of
        /// the pixel furthest from it, the glyphs' core.
        struct Ink {
            var x = 0.0
            var y = 0.0
            var mass = 0.0
            var core: [UInt8] = []
        }

        func ink(in columns: Range<Int>) -> Ink {
            var ink = Ink()
            var furthest = 0
            for row in 0 ..< height {
                for column in columns {
                    let index = (row * width + column) * 4
                    // Written out: a `map` a pixel took most of the test in a Debug build.
                    let distance = max(
                        abs(Int(bytes[index]) - Int(bytes[0])),
                        abs(Int(bytes[index + 1]) - Int(bytes[1])),
                        abs(Int(bytes[index + 2]) - Int(bytes[2])),
                    )
                    // Under a few levels is the ground's own noise.
                    guard distance > 8 else { continue }
                    let weight = Double(distance)
                    ink.x += weight * Double(column)
                    ink.y += weight * Double(row)
                    ink.mass += weight
                    if distance > furthest {
                        furthest = distance
                        ink.core = Array(bytes[index ..< index + 3])
                    }
                }
            }
            if ink.mass > 0 {
                ink.x /= ink.mass
                ink.y /= ink.mass
            }
            return ink
        }
    }
}

#endif
