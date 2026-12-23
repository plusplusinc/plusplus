import Foundation
import Testing
@testable import WorkoutStore

@Suite("A set's values up from the same set the time before")
struct ValuesUpTests {
    private typealias Fixture = LogFixture

    private func numbers(_ target: SetTarget, _ weight: Weight? = nil) -> SetNumbers {
        SetNumbers(target: target, weight: weight)
    }

    @Test("Weight, reps, and time are each up on their own")
    func eachOnItsOwn() {
        let eight135 = numbers(.reps(8), Fixture.pounds(135))
        #expect(numbers(.reps(10), Fixture.pounds(125)).valuesUp(from: eight135) == .reps)
        #expect(numbers(.reps(6), Fixture.pounds(145)).valuesUp(from: eight135) == .weight)
        #expect(numbers(.reps(9), Fixture.pounds(140)).valuesUp(from: eight135)
            == [.weight, .reps])
        #expect(numbers(.time(seconds: 40)).valuesUp(from: numbers(.time(seconds: 30))) == .time)
        #expect(numbers(.reps(6), Fixture.pounds(10)).valuesUp(from: numbers(.reps(10)))
            == .weight)
    }

    @Test("Equal, lower, reps against time, and no earlier set are up in nothing")
    func nothingUp() {
        let eight135 = numbers(.reps(8), Fixture.pounds(135))
        #expect(eight135.valuesUp(from: eight135).isEmpty)
        #expect(numbers(.reps(6), Fixture.pounds(125)).valuesUp(from: eight135).isEmpty)
        #expect(numbers(.time(seconds: 60)).valuesUp(from: numbers(.reps(8))).isEmpty)
        #expect(eight135.valuesUp(from: nil).isEmpty)
    }

    @Test("Pounds against kilograms compare by mass")
    func byMass() {
        let pounds = numbers(.reps(5), Fixture.pounds(100))
        #expect(numbers(.reps(5), Weight(45.359237, .kilograms)).valuesUp(from: pounds).isEmpty)
        #expect(numbers(.reps(5), Weight(46, .kilograms)).valuesUp(from: pounds) == .weight)
    }

    @Test("A round compares with the round at the same place, a side with the same side")
    func samePlaceSameSide() {
        let before = Fixture.workoutSession(daysAgo: 2, [
            Fixture.set("lunge", round: 1, .reps(8), side: .left),
            Fixture.set("lunge", round: 1, .reps(10), side: .right),
            Fixture.set("lunge", round: 2, .reps(6), side: .left),
        ]).loggedExercises(in: .builtIn)[0]
        // Right first this time: each side still meets its own.
        let now = Fixture.workoutSession(daysAgo: 0, [
            Fixture.set("lunge", round: 1, .reps(9), side: .right),
            Fixture.set("lunge", round: 1, .reps(9), side: .left),
            Fixture.set("lunge", round: 2, .reps(7), side: .left),
            Fixture.set("lunge", round: 2, .reps(7), side: .right),
            Fixture.set("lunge", round: 3, .reps(12), side: .left),
        ]).loggedExercises(in: .builtIn)[0]
        #expect(now.valuesUp(from: before) == [[[], .reps], [.reps, []], [[]]])
        #expect(now.valuesUp(from: nil) == [[[], []], [[], []], [[]]])
    }
}
