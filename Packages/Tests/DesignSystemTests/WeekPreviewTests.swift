import Testing
@testable import DesignSystem

@Suite("Routine's preview of the days ahead")
struct WeekPreviewTests {
    @Test("VoiceOver hears each day in full and its workout, today's said to be today")
    func spoken() {
        let preview = WeekPreview([
            .init(weekday: "Tue", spokenWeekday: "Tuesday", workout: "Pull", isToday: true),
            .init(weekday: "Thu", spokenWeekday: "Thursday", workout: "Legs", isToday: false),
        ])
        #expect(preview.spoken == "Today, Tuesday, Pull. Thursday, Legs.")
    }
}
