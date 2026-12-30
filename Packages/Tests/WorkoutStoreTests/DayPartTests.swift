import Testing
import WorkoutStore

/// The name a subroutine's card has from its times.
@Suite("Day part")
struct DayPartTests {
    @Test("Morning runs to noon, Afternoon to 5:00 PM, Evening to midnight", arguments: [
        (0, 0, "Morning"), (11, 55, "Morning"),
        (12, 0, "Afternoon"), (16, 55, "Afternoon"),
        (17, 0, "Evening"), (23, 55, "Evening"),
    ])
    func bounds(hour: Int, minute: Int, name: String) {
        let times = WorkoutTimes(usual: hour * 60 + minute)
        let subroutine = Subroutine(trainingDays: [2], times: times)
        #expect(subroutine.dayPart.name == name)
    }

    /// The part with mornings at 7:00 on `days`, but for the days in `byDay`.
    private func part(_ byDay: [Int: Int], days: Set<Int> = [2, 3, 5, 6]) -> DayPart {
        Subroutine(
            trainingDays: days,
            times: WorkoutTimes(.variable, usual: 7 * 60, byDay: byDay),
        ).dayPart
    }

    @Test("With times that differ by day, the time most of the training days have")
    func mostDays() {
        #expect(part([6: 18 * 60]) == .morning)
        #expect(part([3: 18 * 60, 5: 18 * 60, 6: 18 * 60]) == .evening)
        // Two mornings at different times are not one time: the two evenings are the most.
        #expect(part([2: 6 * 60, 5: 18 * 60, 6: 18 * 60]) == .evening)
        // A day off keeps its time, and doesn't count.
        #expect(part([1: 18 * 60, 4: 18 * 60, 7: 18 * 60, 6: 18 * 60]) == .morning)
    }

    @Test("Tied, the earliest time; with no day chosen, the usual one")
    func tiedOrNone() {
        #expect(part([5: 18 * 60, 6: 18 * 60]) == .morning)
        #expect(part([2: 18 * 60, 3: 18 * 60], days: []) == .morning)
    }
}
