import Foundation
import Testing
import WorkoutRules

/// Routine's cards: their names, and one added, last, or removed.
@Suite("Routine's cards")
struct RoutineCardsTests {
    /// A subroutine at `hour` every day.
    private func at(_ hour: Int, name: String = "") -> Subroutine {
        Subroutine(
            name: name,
            trainingDays: Set(1 ... 7),
            times: WorkoutTimes(usual: hour * 60),
        )
    }

    private func names(_ subroutines: Subroutine...) -> [String] {
        let routine = Routine(subroutines)
        return subroutines.map { routine.name(of: $0.id) }
    }

    @Test("A new install's is made named Main, each added one New subroutine, at any time")
    func made() {
        var routine = Routine()
        #expect(routine.first.name == "Main")
        _ = routine.add(seed: 1)
        _ = routine.add(seed: 1)
        #expect(routine.subroutines.map(\.name) == ["Main", "New subroutine", "New subroutine"])
        routine.editEach { $0.times.setUsual(20 * 60) }
        #expect(routine.subroutines.map { routine.name(of: $0.id) }
            == ["Main", "New subroutine", "New subroutine"])
    }

    @Test("Ones stored unnamed read Main, the first made, and New subroutine, the rest")
    func unnamed() {
        #expect(names(at(18)) == ["Main"])
        #expect(names(at(18), at(7), at(6)) == ["Main", "New subroutine", "New subroutine"])
        #expect(names(at(18, name: "Runs"), at(7)) == ["Runs", "New subroutine"])
    }

    @Test("An add or a delete stores what the unnamed show, so none changes later")
    func keepsShown() {
        let first = at(18)
        let routine = Routine([first, at(7)])
        var added = routine
        _ = added.add(seed: 1)
        #expect(added.subroutines.map(\.name) == ["Main", "New subroutine", "New subroutine"])
        var deleted = routine
        deleted.delete(first.id)
        #expect(deleted.subroutines.map(\.name) == ["New subroutine"])
    }

    @Test("A workout's menu offers every subroutine while it is in none, and none once in one")
    func offered() {
        let workout = UUID()
        let without = Routine([at(18), at(7)])
        #expect(without.subroutines(having: workout).isEmpty)
        #expect(without.subroutinesOffered(to: workout) == without.subroutines)
        let second = Subroutine(order: [workout])
        let with = Routine([at(18), second])
        #expect(with.subroutines(having: workout) == [second])
        #expect(with.subroutinesOffered(to: workout).isEmpty)
    }

    @Test("A typed name is trimmed and may be another's; blank changes nothing")
    func rename() {
        var routine = Routine()
        let new = routine.add(seed: 1)
        routine.rename(new, to: " Before the kids are up\n")
        for blank in ["", " \n"] {
            routine.rename(new, to: blank)
            #expect(routine.name(of: new) == "Before the kids are up")
        }
        routine.rename(new, to: "Main")
        #expect(routine.subroutines.map(\.name) == ["Main", "Main"])
    }

    @Test("A new one goes last, empty, at 7:00 AM, with that taken 6:00 PM, with both taken noon")
    func added() throws {
        var routine = Routine([at(9), at(20)])
        var times: [Int] = []
        for _ in 0 ..< 4 {
            let id = routine.add(seed: 1)
            let new = try #require(routine[id])
            #expect(new.order.isEmpty)
            #expect(new.trainingDays.isEmpty)
            #expect(routine.subroutines.last == new)
            times.append(new.times.usual)
        }
        #expect(times == [7 * 60, 18 * 60, 12 * 60, 12 * 60])
    }

    @Test("A time only one day has is taken too, and a day off's isn't")
    func takenByADay() {
        for (days, hour) in [(Set([2, 7]), 12), ([2], 7)] {
            var routine = Routine([Subroutine(
                trainingDays: days,
                times: WorkoutTimes(.variable, usual: 18 * 60, byDay: [7: 7 * 60]),
            )])
            let new = routine.add(seed: 1)
            #expect(routine[new]?.times.usual == hour * 60)
        }
    }

    @Test("One deleted is gone and the rest as they were; the only one stays")
    func deleted() {
        let (evening, morning) = (at(18), at(7, name: "Runs"))
        var routine = Routine([evening, morning])
        routine.delete(evening.id)
        #expect(routine.subroutines == [morning])
        routine.delete(morning.id)
        #expect(routine.subroutines == [morning])
    }
}
