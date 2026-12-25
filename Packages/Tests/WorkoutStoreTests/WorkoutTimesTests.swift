import Foundation
import Testing
import WorkoutStore

@Suite("The times as the Time sheet sets and shows them")
struct WorkoutTimesTests {
    @Test("It starts at 6:00 AM for every day, and either choice keeps the times set in the other")
    func choosing() {
        var times = WorkoutTimes()
        #expect(times.choice == .constant)
        #expect(times.time(on: 2) == 360)
        times.setUsual(540)
        times.choice = .variable
        times.set(420, on: 3)
        #expect(times.time(on: 2) == 540)
        #expect(times.time(on: 3) == 420)
        times.choice = .constant
        #expect(times.time(on: 3) == 540)
        times.choice = .variable
        #expect(times == WorkoutTimes(.variable, usual: 540, byDay: [3: 420]))
    }

    @Test("A time outside the day, or for no weekday, is never taken")
    func outOfRange() {
        var times = WorkoutTimes(.variable, usual: 1440, byDay: [2: -1, 3: 0, 8: 60])
        #expect(times == WorkoutTimes(.variable, usual: 360, byDay: [3: 0]))
        times.setUsual(-1)
        times.set(1440, on: 3)
        times.set(60, on: 0)
        #expect(times == WorkoutTimes(.variable, usual: 360, byDay: [3: 0]))
    }
}
