import Foundation
@testable import DesignSystem

extension HeartRateTrace {
    /// One that hardly moves, over the least a chart covers.
    static let flatSample = HeartRateTrace(
        runs: [(0 ... 60).map {
            CGPoint(x: Double($0) / 60, y: 0.5 + 0.04 * sin(Double($0) / 3))
        }],
        lines: [.init("100", at: 0), .init("120", at: 0.5), .init("140", at: 1)],
        detail: "high 122 bpm",
        marks: [],
        exercises: [],
        spoken: "Heart rate",
    )

    /// `sets` of each of `exercises`, one exercise after another or taking turns, on one line.
    static func sample(
        _ exercises: [String],
        sets: Int = 3,
        takesTurns: Bool = false,
        isRunning: Bool = false,
    ) -> HeartRateTrace {
        let line = (0 ... 120).map { (index: Int) -> CGPoint in
            let place = Double(index) / 120
            let wave = sin(place * Double(exercises.count * sets) * 2 * .pi - 1.2)
            return CGPoint(x: place, y: 0.45 + 0.25 * place + 0.3 * wave)
        }
        let count = exercises.count * sets
        let order = (0 ..< count).map { takesTurns ? $0 % exercises.count : $0 / sets }
        let width = 1 / Double(count)
        return HeartRateTrace(
            runs: [line],
            lines: [.init("100", at: 0.1), .init("120", at: 0.4), .init("140", at: 0.7)],
            detail: "high 161 bpm",
            marks: order.enumerated().map { index, exercise in
                let place = line[Int((Double(index) + 0.6) * width * 120)]
                return .init(
                    id: index,
                    exercise: exercises[exercise],
                    name: exercises[exercise],
                    detail: "Set 1 of \(sets) · 148 bpm",
                    spoken: "",
                    at: place,
                )
            },
            exercises: exercises.enumerated().map { index, name in
                .init(
                    id: name,
                    name: name,
                    detail: "avg 138 · high 160 bpm",
                    spoken: "",
                    stretches: order.enumerated().filter { $1 == index }
                        .map { Double($0.offset) * width ... Double($0.offset + 1) * width },
                )
            },
            spoken: "Heart rate",
            newest: isRunning ? line.last : nil,
        )
    }
}
