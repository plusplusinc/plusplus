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

    @Test("Each has its time's name, the second made with it numbered, whichever is earlier")
    func numbered() {
        let names = names(at(8), at(18), at(7), at(6))
        #expect(names == ["Morning", "Evening", "Morning 2", "Morning 3"])
    }

    @Test("A typed name takes no number, and a time's name goes past one typed the same")
    func typed() {
        #expect(names(at(7, name: "Runs"), at(7)) == ["Runs", "Morning"])
        #expect(names(at(18, name: "morning"), at(7)) == ["morning", "Morning 2"])
        let names = names(at(7), at(18, name: "Morning 2"), at(7))
        #expect(names == ["Morning", "Morning 2", "Morning 3"])
    }

    @Test("A typed name stays as the time changes; cleared, it follows the time again")
    func rename() {
        let id = UUID()
        var routine = Routine([Subroutine(id: id, times: WorkoutTimes(usual: 7 * 60))])
        routine.rename(id, to: " Before the kids are up\n")
        routine.edit(id) { $0.times.setUsual(18 * 60) }
        #expect(routine.name(of: id) == "Before the kids are up")
        #expect(routine.timeName(of: id) == "Evening")
        for cleared in ["", "  ", "Evening"] {
            var follows = routine
            follows.rename(id, to: cleared)
            #expect(follows.name(of: id) == "Evening")
            follows.edit(id) { $0.times.setUsual(7 * 60) }
            #expect(follows.name(of: id) == "Morning", "\"\(cleared)\"")
        }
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

    @Test("One removed is gone and the rest as they were; the only one stays")
    func removed() {
        let (evening, morning) = (at(18), at(7))
        var routine = Routine([evening, morning])
        routine.remove(evening.id)
        #expect(routine.subroutines == [morning])
        routine.remove(morning.id)
        #expect(routine.subroutines == [morning])
    }
}
