import Foundation
import Testing
@testable import WorkoutRules

/// The current exercise's sets as its line shows them (`LiveWorkout.line(of:)`): each set's
/// state, numbers, and what a tap on it opens, and the words its label and VoiceOver read.
@Suite("An exercise's line")
struct LineTests {
    private static let locale = Locale(identifier: "en_US")

    @Test("Three sets, the first logged short: its numbers, the current set, a set to come")
    func threeSets() throws {
        let bench = try SetNumbersTests.bench()
        let first = SetNumbersTests.set(bench, round: 1)
        let live = try #require(bench.handling(
            .did(.log(first, done: SetNumbersTests.eightAt35)),
            at: SetNumbersTests.at(10),
        ))
        let line = live.line(of: first.row)
        #expect(line.map(\.state) == [.logged, .current, .toCome])
        #expect(line.map { $0.label(resting: false, locale: Self.locale).full }
            == ["8×35", "10×35", "10×35"])
        #expect(line.map(\.set) == [first, SetNumbersTests.set(bench, round: 2), nil])
        #expect(line[0].spoken(resting: false, locale: Self.locale)
            == "logged, 8 reps, 35 pounds")
    }

    @Test("Labels read reps and weight, reps alone, a time, and a time with a weight")
    func labels() {
        let cases: [(SetNumbers, [String])] = [
            (SetNumbers(target: .reps(10), weight: Weight(27.5, .pounds)), ["10×27.5", "10"]),
            (SetNumbers(target: .reps(10), weight: nil), ["10", "10"]),
            (SetNumbers(target: .time(seconds: 22), weight: nil), ["0:22", "0:22"]),
            (
                SetNumbers(target: .time(seconds: 30), weight: Weight(35, .pounds)),
                ["0:30×35", "0:30"],
            ),
        ]
        for (numbers, expected) in cases {
            let label = numbers.lineLabel(locale: Self.locale)
            #expect([label.full, label.short] == expected)
        }
    }

    @Test("A timed set opens nothing until logged unless it holds a weight; logged, its time")
    func timed() throws {
        let plank = try TimedSetTests.started(TimedSetTests.workout())
        let row = try #require(plank.currentExercise)
        #expect(plank.line(of: row.id).first?.set == nil)
        let logged = try TimedSetTests.logged(plank, at: 40)
        let first = try #require(logged.line(of: row.id).first)
        #expect(first.state == .logged)
        #expect(first.set != nil)
        #expect(first.label(resting: false, locale: Self.locale).full == "0:30")

        var carry = try WorkoutExercise.builtIn("Farmer\u{2019}s carry") { $0.sets = 2 }
        carry.plan.target = .time(seconds: 30)
        carry.plan.weight = Weight(50, .pounds)
        let carrying = TimedSetTests.started(Workout(exercises: [carry]))
        #expect(carrying.line(of: carry.id).first?.set == carrying.currentSet)
    }
}

extension LineTests {
    @Test("While a rest runs, the set whose turn comes reads \"next\", never \"current\"")
    func nextWhileResting() {
        #expect(LineSet.State.current.spoken(resting: true) == "next")
        #expect(LineSet.State.current.spoken(resting: false) == "current")
        #expect([LineSet.State.logged, .toCome].map { $0.spoken(resting: true) }
            == ["logged", "to come"])
    }
}
