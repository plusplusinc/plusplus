import Foundation
@testable import DesignSystem

extension HeartRateTrace {
    /// One that hardly moves, over the least a chart covers.
    static let flatSample = HeartRateTrace(
        runs: [(0 ... 60).map {
            CGPoint(x: Double($0) / 60, y: 0.5 + 0.04 * sin(Double($0) / 3))
        }],
        lines: [.init("100", at: 0), .init("120", at: 0.5), .init("140", at: 1)],
        figures: ["low 116", "avg 119", "high 122"],
        spoken: "Heart rate",
    )

    /// A workout's, up and down with each of nine sets.
    static let sample = HeartRateTrace(
        runs: [(0 ... 120).map { index in
            let place = Double(index) / 120
            let wave = sin(place * 9 * 2 * .pi - 1.2)
            return CGPoint(x: place, y: 0.45 + 0.25 * place + 0.3 * wave)
        }],
        lines: [.init("100", at: 0.1), .init("120", at: 0.4), .init("140", at: 0.7)],
        figures: ["low 102", "avg 132", "high 161"],
        range: 95 ... 160,
        spoken: "Heart rate",
    )
}
