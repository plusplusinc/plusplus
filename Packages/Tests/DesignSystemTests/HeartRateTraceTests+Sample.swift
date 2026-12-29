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
        range: 99 ... 139,
        spoken: "Heart rate",
    )

    /// As uneven as a real one, made up: up and down at every point, unevenly apart, with two
    /// stretches missing.
    static let jagged: HeartRateTrace = {
        var state: UInt64 = 7
        func random() -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(state >> 33) / Double(UInt64(1) << 31)
        }
        var runs: [[CGPoint]] = [[]]
        var x = 0.0
        while x < 1 {
            if (0.3 ... 0.36).contains(x) || (0.61 ... 0.64).contains(x) {
                if runs.last?.isEmpty == false {
                    runs.append([])
                }
            } else {
                runs[runs.count - 1].append(
                    CGPoint(x: x, y: 0.5 + 0.3 * sin(x * 40) + 0.36 * (random() - 0.5)),
                )
            }
            x += 0.002 + 0.012 * random()
        }
        return HeartRateTrace(
            runs: runs,
            lines: [.init("120", at: 0.35), .init("140", at: 0.7)],
            figures: ["low 96", "avg 124", "high 158"],
            range: 90 ... 160,
            spoken: "",
        )
    }()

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

extension FinishedChart.Part {
    /// An exercise done in `bands` of `trace`, its high and low where the line has them.
    init(_ name: String, in bands: [ClosedRange<Double>], of trace: HeartRateTrace) {
        let own = trace.runs.joined().filter { point in bands.contains { $0.contains(point.x) } }
        let moment = { (point: CGPoint) in
            FinishedChart.Moment(beats: trace.beats(at: point), at: point.x)
        }
        self.init(
            exercise: 0,
            name: name,
            bands: bands,
            high: own.max { $0.y < $1.y }.map(moment),
            low: own.min { $0.y < $1.y }.map(moment),
        )
    }
}
