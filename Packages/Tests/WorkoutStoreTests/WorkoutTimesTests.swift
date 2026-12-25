import Foundation
import Testing
import WorkoutStore

@Suite("The times as the Time sheet sets and shows them")
struct WorkoutTimesTests {
    @Test("A first choice starts at 6:00 PM, and None brings the days' own times back after it")
    func choosing() {
        var times = WorkoutTimes()
        #expect(times.choice == .none)
        times.choose(.constant)
        #expect(times == WorkoutTimes(usual: 1080))
        times.choose(.variable)
        times.set(420, on: 3)
        #expect(times.choice == .variable)
        times.choose(.none)
        #expect(times.choice == .none)
        #expect(times.time(on: 3) == nil)
        times.choose(.variable, startingAt: 540)
        #expect(times.time(on: 2) == 540)
        #expect(times.time(on: 3) == 420)
        // Set already, a choice leaves the usual time.
        times.choose(.constant, startingAt: 60)
        #expect(times.usual == 540)
    }

    @Test("A step lands on the next five minutes, and stops at the day's ends")
    func stepping() {
        #expect(WorkoutTimes.stepped(1080, by: .up) == 1085)
        #expect(WorkoutTimes.stepped(1080, by: .down) == 1075)
        #expect(WorkoutTimes.stepped(1082, by: .up) == 1085)
        #expect(WorkoutTimes.stepped(1082, by: .down) == 1080)
        #expect(WorkoutTimes.stepped(0, by: .down) == nil)
        #expect(WorkoutTimes.stepped(1435, by: .up) == nil)
    }

    @Test("The one time shown for all is the usual, or the most common once no day has it")
    func usualAmong() {
        let times = WorkoutTimes(usual: 1080, byDay: [2: 420, 3: 420, 5: 540], isByDay: true)
        #expect(times.usual(among: [2, 3, 5, 6]) == 1080)
        #expect(times.usual(among: [2, 3, 5]) == 420)
        #expect(times.usual(among: [3, 5]) == 420)
        #expect(times.usual(among: []) == 1080)
    }

    @Test("Times and the ruler's hours read as the person's clock does", arguments: [
        ("en_US", "6:00\u{A0}PM", "6PM", "12AM"),
        ("en_GB", "18:00", "18:00", "00:00"),
        ("en_US@hours=h23", "18:00", "18:00", "00:00"),
    ])
    func words(locale: String, time: String, hour: String, midnight: String) {
        let locale = Locale(identifier: locale)
        #expect(WorkoutTimes.text(of: 1080, locale: locale) == time)
        #expect(WorkoutTimes.rulerText(of: 1080, locale: locale) == hour)
        #expect(WorkoutTimes.rulerText(of: 0, locale: locale) == midnight)
    }
}
