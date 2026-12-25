import Foundation
import Testing
@testable import Session
@testable import Usage

/// Usage data: nothing before a yes, only what was agreed after it, and nothing after a no; what
/// waits for a connection, and a delete. What `AppSession` tells it is `AppSessionUsageTests`'.
@Suite("Sharing usage data")
struct UsageSharingTests {
    private let usage = FakeUsage()
    private let device: DeviceDefaults
    private let defaults: UserDefaults
    private let calendar: Calendar

    init() throws {
        device = DeviceDefaults()
        defaults = try #require(UserDefaults(suiteName: device.name))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        self.calendar = calendar
    }

    /// As at a launch over the same device.
    private func launched() -> UsageSharing {
        UsageSharing(client: usage.client, defaults: defaults, calendar: calendar)
    }

    /// `hour` o'clock on the `day`th day after the first of April.
    private func at(_ day: Int, _ hour: Int = 18) throws -> Date {
        try #require(calendar.date(
            from: DateComponents(year: 2027, month: 4, day: 1 + day, hour: hour),
        ))
    }

    /// A log whose first workout was on day 0 and whose latest, its `count`th, was on `day`.
    private func history(count: Int, latest day: Int) throws -> UsageSharing.History {
        try UsageSharing.History(
            count: count,
            first: at(0),
            latest: .init(id: UUID(), startedAt: at(day, 17), endedAt: at(day)),
        )
    }

    private var sent: [String] {
        usage.events.map(\.event)
    }

    @Test("Before a yes, a workout and an opened app make no number and send nothing")
    func nothingBeforeAYes() async throws {
        let sharing = launched()
        try sharing.opened(workoutsSaved: 1, hasRoutine: false, at: at(0))
        try sharing.started(at: at(0))
        try sharing.finished(UUID(), at: at(0))
        await sharing.sendingEnded()
        #expect(sent.isEmpty)
        #expect(defaults.object(forKey: UsageSharing.key) == nil)
    }

    @Test("A yes sends the latest workout and no other, under one random number")
    func yesSendsTheLatest() async throws {
        let sharing = launched()
        try sharing.share(history(count: 3, latest: 4))
        await sharing.sendingEnded()
        #expect(sent == ["workout_started", "workout_finished"])
        #expect(Set(usage.events.map(\.person)).count == 1)
        let finish = try #require(usage.events.last)
        #expect(finish.properties == [
            "day": .int(4),
            "number": .int(3),
            "$process_person_profile": .bool(false),
            "$geoip_disable": .bool(true),
        ])
    }

    @Test("A no keeps only the answer: no number, and nothing sent from then on")
    func noSendsNothing() async throws {
        let sharing = launched()
        sharing.stop()
        try sharing.finished(UUID(), at: at(1))
        await sharing.sendingEnded()
        #expect(sent.isEmpty)
        #expect(!sharing.hasSent)
        #expect(launched().answer == .declined)
    }

    @Test("A build with no client can't share")
    func noClient() throws {
        let sharing = UsageSharing(client: nil, defaults: defaults, calendar: calendar)
        try sharing.share(history(count: 1, latest: 0))
        #expect(!sharing.isAvailable)
        #expect(sharing.answer == nil)
    }

    @Test("The app opened is told once a day, by the phone's calendar, across a relaunch")
    func openedOnceADay() async throws {
        let sharing = launched()
        try sharing.share(history(count: 1, latest: 0))
        try sharing.opened(workoutsSaved: 2, hasRoutine: true, at: at(0, 19))
        try sharing.opened(workoutsSaved: 2, hasRoutine: true, at: at(0, 23))
        await sharing.sendingEnded()
        let relaunched = launched()
        try relaunched.opened(workoutsSaved: 2, hasRoutine: true, at: at(0, 23))
        try relaunched.opened(workoutsSaved: 4, hasRoutine: true, at: at(1, 0))
        await relaunched.sendingEnded()
        let opens = usage.events.filter { $0.event == "app_opened" }
        #expect(opens.map { $0.properties["day"] } == [.int(0), .int(1)])
        #expect(opens.map { $0.properties["workouts_saved"] } == [.string("2-3"), .string("4+")])
        #expect(opens.last?.properties["has_routine"] == .string("yes"))
    }

    @Test("Turned on before any workout, days count from the first finish, which is number 1")
    func turnedOnBeforeAWorkout() async throws {
        let sharing = launched()
        sharing.share(UsageSharing.History())
        try sharing.opened(workoutsSaved: 0, hasRoutine: false, at: at(0))
        try sharing.started(at: at(2))
        try sharing.finished(UUID(), at: at(2))
        try sharing.finished(UUID(), at: at(5))
        await sharing.sendingEnded()
        #expect(usage.events.map { $0.properties["day"] } == [nil, nil, .int(0), .int(3)])
        #expect(usage.events.map { $0.properties["number"] } == [nil, nil, .int(1), .int(2)])
    }

    @Test("What PostHog doesn't take waits, through a relaunch, and goes once, unchanged")
    func waitsOffline() async throws {
        usage.isOffline.withLock { $0 = true }
        let sharing = launched()
        try sharing.share(history(count: 1, latest: 0))
        await sharing.sendingEnded()
        #expect(sent.isEmpty)
        usage.isOffline.withLock { $0 = false }
        let relaunched = launched()
        try relaunched.opened(workoutsSaved: 1, hasRoutine: false, at: at(1))
        await relaunched.sendingEnded()
        #expect(sent == ["workout_started", "workout_finished", "app_opened"])
        try relaunched.opened(workoutsSaved: 1, hasRoutine: false, at: at(1))
        await relaunched.sendingEnded()
        #expect(sent.count == 3)
    }

    @Test("Told while a request is out, an event goes in the next one, and none goes twice")
    func toldDuringARequest() async throws {
        usage.holdsNext.withLock { $0 = true }
        let sharing = launched()
        try sharing.share(history(count: 1, latest: 0))
        await usage.requestHeld()
        try sharing.started(at: at(1))
        usage.release()
        await sharing.sendingEnded()
        #expect(usage.taken.withLock { $0.map(\.count) } == [2, 1])
    }

    @Test("Turned off, what waits is dropped; on again, the same workout isn't told twice")
    func offAndOn() async throws {
        let sharing = launched()
        let log = try history(count: 1, latest: 0)
        sharing.share(log)
        await sharing.sendingEnded()
        usage.isOffline.withLock { $0 = true }
        try sharing.started(at: at(1))
        await sharing.sendingEnded()
        sharing.stop()
        usage.isOffline.withLock { $0 = false }
        try sharing.opened(workoutsSaved: 1, hasRoutine: false, at: at(1))
        await sharing.sendingEnded()
        #expect(sent == ["workout_started", "workout_finished"])
        sharing.share(log)
        try sharing.finished(UUID(), at: at(2))
        await sharing.sendingEnded()
        #expect(sent == ["workout_started", "workout_finished", "workout_finished"])
        #expect(Set(usage.events.map(\.person)).count == 1)
    }

    @Test("A delete marks the number sent under, stops sharing, and waits for a connection")
    func delete() async throws {
        let sharing = launched()
        try sharing.share(history(count: 1, latest: 0))
        await sharing.sendingEnded()
        usage.isOffline.withLock { $0 = true }
        try sharing.requestDelete(at: at(3))
        await sharing.sendingEnded()
        #expect(sharing.answer == .declined)
        #expect(!sharing.hasSent)
        usage.isOffline.withLock { $0 = false }
        let relaunched = launched()
        try relaunched.opened(workoutsSaved: 1, hasRoutine: false, at: at(4))
        await relaunched.sendingEnded()
        let mark = try #require(usage.events.last)
        #expect(sent == ["workout_started", "workout_finished", "$set"])
        #expect(mark.person == usage.events.first?.person)
        #expect(mark.properties == [
            "$set": .marks(["delete_requested": true]),
            "$process_person_profile": .bool(true),
            "$geoip_disable": .bool(true),
        ])
        #expect(try relaunched.deleteUnderWay(at: at(32)) == at(3))
        #expect(try relaunched.deleteUnderWay(at: at(33)) == nil)
    }

    @Test("Shared again after a delete, the person has a new number")
    func newNumberAfterADelete() async throws {
        let sharing = launched()
        let log = try history(count: 1, latest: 0)
        sharing.share(log)
        await sharing.sendingEnded()
        try sharing.requestDelete(at: at(1))
        sharing.share(log)
        await sharing.sendingEnded()
        let people = usage.events.filter { $0.event == "workout_finished" }.map(\.person)
        #expect(people.count == 2)
        #expect(Set(people).count == 2)
    }

    @Test("With nothing sent there is nothing to delete")
    func nothingToDelete() async throws {
        let sharing = launched()
        try sharing.requestDelete(at: at(0))
        await sharing.sendingEnded()
        #expect(sent.isEmpty)
        #expect(try sharing.deleteUnderWay(at: at(0)) == nil)
    }

    @Test("A finish past the tenth is sent as 11")
    func numberStopsAtEleven() async throws {
        let sharing = launched()
        try sharing.share(history(count: 40, latest: 30))
        await sharing.sendingEnded()
        #expect(usage.events.last?.properties["number"] == .int(11))
    }

    @Test("The request holds the token and the messages, and names no phone")
    func request() throws {
        let message = try UsageMessage(.workoutStarted(day: 2), of: UUID(), at: at(2))
        let request = try UsageClient.request([message], token: "phc_test")
        #expect(request.url?.absoluteString == "https://us.i.posthog.com/batch/")
        #expect(request.value(forHTTPHeaderField: "User-Agent") == "PlusPlus")
        let body = try #require(request.httpBody)
        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(Set(json.keys) == ["api_key", "batch"])
        #expect(json["api_key"] as? String == "phc_test")
        let sent = try #require((json["batch"] as? [[String: Any]])?.first)
        #expect(Set(sent.keys) == ["uuid", "distinct_id", "event", "timestamp", "properties"])
        #expect(sent["timestamp"] as? String == "2027-04-03T22:00:00Z")
    }
}
