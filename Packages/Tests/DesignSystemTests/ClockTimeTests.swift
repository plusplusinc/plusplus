import Foundation
import Testing
@testable import DesignSystem

@Suite("A time in its parts, as the person's clock writes it")
struct ClockTimeTests {
    private func evening(_ locale: String) -> ClockTime {
        ClockTime(minutes: 1080, locale: Locale(identifier: locale))
    }

    @Test("On a 12-hour clock, the period is apart from the time")
    func twelveHours() {
        let clock = evening("en_US")
        #expect(clock.whole == "6:00\u{A0}PM")
        #expect(clock.short == "6\u{A0}PM")
        #expect(clock.time == "6:00")
        #expect(clock.hour == "6")
        #expect(clock.minute == "00")
        #expect(clock.period == "PM")
        #expect(!clock.isPeriodFirst)
    }

    @Test("On a 24-hour clock there is none", arguments: ["en_GB", "en_US@hours=h23"])
    func twentyFourHours(locale: String) {
        let clock = evening(locale)
        #expect(clock.whole == "18:00")
        #expect(clock.short == "18:00")
        #expect(clock.time == "18:00")
        #expect(clock.hour == "18")
        #expect(clock.period == nil)
    }

    @Test("Past the hour its short form keeps the minutes, and midnight is 12")
    func short() {
        let locale = Locale(identifier: "en_US")
        #expect(ClockTime(minutes: 390, locale: locale).short == "6:30\u{A0}AM")
        #expect(ClockTime(minutes: 0, locale: locale).short == "12\u{A0}AM")
    }

    @Test("Korean writes the period first")
    func periodFirst() {
        let clock = evening("ko_KR")
        #expect(clock.isPeriodFirst)
        #expect(clock.time == "6:00")
    }
}
