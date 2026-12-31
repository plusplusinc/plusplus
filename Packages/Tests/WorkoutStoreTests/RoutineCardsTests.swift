import Foundation
import Testing
import WorkoutStore

/// Routine's cards: their order, their names, and one added or removed.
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

    @Test("They go by time of day, and at one time in the order made")
    func order() {
        let (evening, noon, late, morning) = (at(18), at(12), at(18), at(7))
        #expect(Routine([evening, noon, late, morning]).cards == [morning, noon, evening, late])
        // By the time most of its days have, not one day's earlier.
        var mostlyLate = at(18)
        mostlyLate.times = WorkoutTimes(.variable, usual: 18 * 60, byDay: [7: 6 * 60])
        #expect(Routine([mostlyLate, morning]).cards == [morning, mostlyLate])
    }

    /// Whether mornings at 7:00 on `days`, but for the days in `byDay`, come before a noon.
    private func isBeforeNoon(_ byDay: [Int: Int], days: Set<Int> = [2, 3, 5, 6]) -> Bool {
        let mixed = Subroutine(
            trainingDays: days,
            times: WorkoutTimes(.variable, usual: 7 * 60, byDay: byDay),
        )
        return Routine([at(12), mixed]).cards.first == mixed
    }

    @Test("With times that differ by day, one goes by the time most of its training days have")
    func mostDays() {
        #expect(isBeforeNoon([6: 18 * 60]))
        #expect(!isBeforeNoon([3: 18 * 60, 5: 18 * 60, 6: 18 * 60]))
        // Two mornings at different times are not one time: the two evenings are the most.
        #expect(!isBeforeNoon([2: 6 * 60, 5: 18 * 60, 6: 18 * 60]))
        // A day off keeps its time, and doesn't count.
        #expect(isBeforeNoon([1: 18 * 60, 4: 18 * 60, 7: 18 * 60, 6: 18 * 60]))
        // Tied, the earliest; with no day chosen, the usual one.
        #expect(isBeforeNoon([5: 18 * 60, 6: 18 * 60]))
        #expect(isBeforeNoon([2: 18 * 60, 3: 18 * 60], days: []))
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

    @Test("A new one is empty, at 7:00 AM, with that taken 6:00 PM, with both taken noon")
    func added() throws {
        var routine = Routine([at(9)])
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
