import Foundation
import Testing
@testable import WorkoutRules

/// When a comment was written, as its row reads it.
@Suite("Exercise comment, its time")
struct ExerciseCommentTextTests {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    /// 3:42 PM on December 24, 2026, in the calendar's own time zone.
    private static let written = Date(timeIntervalSince1970: 1_798_126_920)

    private static func text(
        after seconds: TimeInterval,
        isNewest: Bool = true,
        in locale: String = "en_US",
    ) -> String {
        let comment = ExerciseComment(
            exerciseID: "push-up",
            text: "Slow",
            writtenAt: written,
        )
        return comment.whenText(
            at: written + seconds,
            isNewest: isNewest,
            locale: Locale(identifier: locale),
            calendar: calendar,
        )
        // The space before AM and PM is a narrow one.
        .replacing("\u{202F}", with: " ")
    }

    private static let hour: TimeInterval = 3600

    @Test("Now for a minute, its time that day, its date after, with the year once it's past")
    func reads() {
        #expect(Self.text(after: 0) == "Now")
        #expect(Self.text(after: 59) == "Now")
        #expect(Self.text(after: 60) == "3:42 PM")
        #expect(Self.text(after: 8 * Self.hour) == "3:42 PM")
        #expect(Self.text(after: 9 * Self.hour) == "Dec 24")
        #expect(Self.text(after: 8 * 24 * Self.hour) == "Dec 24, 2026")
    }

    @Test("A comment a moment ahead of the clock reads Now")
    func aheadOfTheClock() {
        #expect(Self.text(after: -1) == "Now")
    }

    @Test("Only the newest reads Now, so two written in one minute never both do")
    func onlyTheNewest() {
        #expect(Self.text(after: 5, isNewest: false) == "3:42 PM")
        #expect(Self.text(after: 9 * Self.hour, isNewest: false) == "Dec 24")
    }

    @Test("The time and date follow the phone's region")
    func region() {
        #expect(Self.text(after: 60, in: "en_GB") == "15:42")
        #expect(Self.text(after: 9 * Self.hour, in: "en_GB") == "24 Dec")
    }
}
