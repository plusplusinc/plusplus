import SwiftUI
import Testing
@testable import DesignSystem

@Suite("A finished workout's heart rate line, some of it purple")
@MainActor
struct HeartRateStrokeTests {
    /// How much of each pixel is covered, drawn at three times its size.
    private func coverage(open: Int?) throws
        -> [UInt8]
    {
        let renderer = ImageRenderer(
            content: HeartRateStroke(trace: .jagged, sets: [sets, []], open: open, side: 1)
                .frame(width: 370, height: 92)
                .padding(4),
        )
        renderer.scale = 3
        let image = try #require(renderer.cgImage)
        var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let context = try #require(CGContext(
            data: &pixels,
            width: image.width,
            height: image.height,
            bitsPerComponent: 8,
            bytesPerRow: image.width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue,
        ))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return stride(from: 3, to: pixels.count, by: 4).map { pixels[$0] }
    }

    /// Two short, one to a gap and one from a run's end, and one of no length.
    private let sets = [0 ... 0.09, 0.14 ... 0.143, 0.25 ... 0.33, 0.5 ... 0.5, 0.71 ... 1]

    @Test("The line is the same to the pixel, whatever of it is purple")
    func shape() throws {
        let plain = try coverage(open: 1)
        #expect(plain.contains(255))
        #expect(try coverage(open: 0) == plain)
    }
}
