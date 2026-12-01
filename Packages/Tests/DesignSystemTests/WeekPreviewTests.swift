import Testing
@testable import DesignSystem

@Suite("Routine's preview of what comes next")
struct QueuePreviewTests {
    private let preview = QueuePreview([
        .init(workout: "Pull", day: "today"),
        .init(workout: "Legs", day: "Thursday"),
        .init(workout: "Push", day: "Dec 9"),
    ], isUp: true)

    @Test("Each entry reads its workout then its day, and VoiceOver hears them all in order")
    func words() {
        #expect(preview.phrases == ["Pull today", "Legs Thursday", "Push Dec 9"])
        #expect(preview.spoken == "Pull today, Legs Thursday, Push Dec 9")
    }
}
