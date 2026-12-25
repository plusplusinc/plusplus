import SwiftUI
import Testing
@testable import DesignSystem

@Suite("The part of a finished workout's heart rate that is lit")
struct HeartRateLitTests {
    /// Three done one after another.
    private let path = HeartRatePath([
        .init(id: "a", stretches: [0 ... 0.25]),
        .init(id: "b", stretches: [0.25 ... 0.5]),
        .init(id: "c", stretches: [0.5 ... 1]),
    ])

    private func lit(_ rows: RowsOnScreen, picked: String? = nil) -> [ClosedRange<Double>] {
        HeartRateLitShape(path, rows: rows, picked: picked).stretches
    }

    @Test("The whole line at the top of the page, and then what shows, to a part of a row")
    func follows() {
        #expect(lit(.all) == [0 ... 1])
        #expect(lit(.init(top: 1, bottom: 2.5, blend: 1)) == [0.25 ... 0.75])
        #expect(lit(.init(top: 1, bottom: 2.5, blend: 0.5)) == [0.125 ... 0.875], "Halfway there")
        #expect(lit(.init(top: 0.5, bottom: 3, blend: 1)) == [0.125 ... 1])
    }

    @Test("Its edges move evenly with the scroll, from one row to the next")
    func glides() {
        let edges = (0 ... 300).map { path.place(ofRow: Double($0) / 100) }
        let steps = zip(edges, edges.dropFirst()).map { $1 - $0 }
        #expect(steps.allSatisfy { $0 > 0 && $0 < 0.0051 })
    }

    @Test("One open is lit whatever the scroll, and on the way there the edges are in between")
    func picked() {
        let rows = RowsOnScreen(top: 2, bottom: 3, blend: 1)
        #expect(lit(rows, picked: "a") == [0 ... 0.25])
        var shape = HeartRateLitShape(path, rows: rows, picked: "a")
        shape.animatableData.scale(by: 0.5)
        #expect(shape.stretches == [0.25 ... 0.625])
    }

    @Test("A superset's exercises each light every turn of theirs")
    func superset() {
        let path = HeartRatePath([
            .init(id: "a", stretches: [0 ... 0.25, 0.5 ... 0.75]),
            .init(id: "b", stretches: [0.25 ... 0.5, 0.75 ... 1]),
        ])
        #expect(HeartRateLitShape(path, rows: .all, picked: "a").stretches
            == [0 ... 0.25, 0.5 ... 0.75])
        #expect(HeartRateLitShape(path, rows: .all, picked: nil).stretches == [0 ... 1])
    }

    @Test("A touch finds the exercise that drove the line there, and what follows is the last's")
    func touched() {
        let path = HeartRatePath([
            .init(id: "a", stretches: [0 ... 0.3]),
            .init(id: "b", stretches: [0.4 ... 0.9]),
        ])
        #expect(path.exercise(at: 0.1) == "a")
        #expect(path.exercise(at: 0.39) == "b")
        #expect(path.exercise(at: 1) == "b")
        let none = HeartRatePath([])
        #expect(none.exercise(at: 0.5) == nil)
        #expect(HeartRateLitShape(none, rows: .all, picked: nil).stretches == [0 ... 1])
        #expect(HeartRateLitShape(path, rows: .all, picked: "b").stretches == [0.4 ... 1])
    }
}
