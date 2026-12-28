import SwiftUI
import Testing
@testable import DesignSystem

@Suite("A finished workout's heart rate line, some of it purple")
@MainActor
struct HeartRateStrokeTests {
    private struct Picture {
        let width: Int
        /// Red, green, blue, and how much is covered, for each pixel.
        let pixels: [UInt8]

        var coverage: [UInt8] {
            stride(from: 3, to: pixels.count, by: 4).map { pixels[$0] }
        }

        /// How far along the line there is purple, in tenths: it alone has far more blue than
        /// green.
        var purpleTenths: Set<Int> {
            Set(stride(from: 0, to: pixels.count, by: 4).filter {
                Int(pixels[$0 + 2]) > Int(pixels[$0 + 1]) + 60
            }.map { ($0 / 4 % width) * 10 / width })
        }
    }

    /// The line drawn at three times its size.
    private func picture(_ sets: [[ClosedRange<Double>]], open: Int?) throws -> Picture {
        let renderer = ImageRenderer(
            content: HeartRateStroke(trace: .jagged, sets: sets, open: open, side: 1)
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
        return Picture(width: image.width, pixels: pixels)
    }

    /// Two short, one to a gap and one from a run's end, and one of no length.
    private let sets = [0 ... 0.09, 0.14 ... 0.143, 0.25 ... 0.33, 0.5 ... 0.5, 0.71 ... 1]

    @Test("The line is the same to the pixel, whatever of it is purple")
    func shape() throws {
        let plain = try picture([sets, []], open: 1).coverage
        #expect(plain.contains(255))
        #expect(try picture([sets, []], open: 0).coverage == plain)
    }

    @Test("Only the open exercise's sets are purple, and with none open, none")
    func openOnly() throws {
        let exercises = [[0.12 ... 0.18], [0.82 ... 0.88]]
        #expect(try picture(exercises, open: 0).purpleTenths == [1])
        #expect(try picture(exercises, open: 1).purpleTenths == [8])
        #expect(try picture(exercises, open: nil).purpleTenths == [])
    }
}
