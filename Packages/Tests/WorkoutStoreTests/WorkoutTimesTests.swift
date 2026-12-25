import Foundation
import Testing
import WorkoutStore

@Suite("The times as the Time sheet sets and shows them")
struct WorkoutTimesTests {
    @Test("A first choice starts at 6:00 PM; None has no time, and a choice after it has them back")
    func choosing() {
        var times = WorkoutTimes()
        #expect(times.choice == .none)
        times.choose(.constant)
        #expect(times == WorkoutTimes(.constant, usual: 1080))
        times.setUsual(540)
        times.choose(.variable)
        times.set(420, on: 3)
        times.choose(.none)
        #expect(times.time(on: 2) == nil)
        #expect(times.time(on: 3) == nil)
        times.choose(.constant)
        #expect(times.time(on: 3) == 540)
        times.choose(.none)
        times.choose(.variable)
        #expect(times == WorkoutTimes(.variable, usual: 540, byDay: [3: 420]))
    }
}
