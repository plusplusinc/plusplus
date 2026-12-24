import Foundation
@testable import DesignSystem

extension HeartRateTrace {
    /// `sets` of each of `exercises`, one exercise after another or taking turns, on one line.
    static func sample(
        _ exercises: [String],
        sets: Int = 3,
        takesTurns: Bool = false,
    ) -> HeartRateTrace {
        let line = (0 ... 120).map { (index: Int) -> CGPoint in
            let place = Double(index) / 120
            let wave = sin(place * Double(exercises.count * sets) * 2 * .pi - 1.2)
            return CGPoint(x: place, y: 0.45 + 0.25 * place + 0.3 * wave)
        }
        let count = exercises.count * sets
        let order = (0 ..< count).map { takesTurns ? $0 % exercises.count : $0 / sets }
        let width = 1 / Double(count)
        let peak = line.max { $0.y < $1.y } ?? .zero
        let dip = line.min { $0.y < $1.y } ?? .zero
        return HeartRateTrace(
            runs: [line],
            highest: .init("161", at: peak),
            lowest: .init("94", at: dip),
            marks: order.enumerated().map { index, exercise in
                let place = line[Int((Double(index) + 0.6) * width * 120)]
                return .init(
                    id: index,
                    exercise: exercises[exercise],
                    name: exercises[exercise],
                    set: "set 1 of \(sets)",
                    detail: "5 reps · 148 bpm",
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
        )
    }
}
