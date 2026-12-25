import Foundation
import Reminders
import Testing
@testable import Session
@testable import WorkoutStore

@Suite("Reminders chosen, allowed, and scheduled")
struct WorkoutRemindersTests {
    private let defaults: UserDefaults
    private let upcoming = [UpcomingWorkout(
        startsAt: .now.addingTimeInterval(86400),
        workoutID: UUID(),
        isNext: true,
        name: "Push",
        minutes: 45,
    )]

    init() throws {
        defaults = try #require(UserDefaults(suiteName: "WorkoutRemindersTests.\(UUID())"))
    }

    private func reminders(_ fake: FakeReminders) -> WorkoutReminders {
        let reminders = WorkoutReminders(client: fake.client, defaults: defaults)
        reminders.follow(upcoming)
        return reminders
    }

    @Test("Off until chosen; the first choice asks once, and allowed, schedules")
    func chooseAsks() async {
        let fake = FakeReminders(.notAsked)
        let reminders = reminders(fake)
        await reminders.refresh()
        #expect(reminders.status == .off)
        #expect(fake.asks.withLock { $0 } == 0)
        await reminders.choose(.tenMinutes)
        await reminders.landed()
        #expect(reminders.status == .on)
        #expect(fake.waiting?.map(\.body) == ["Push"])
        await reminders.choose(.fiveMinutes)
        #expect(fake.asks.withLock { $0 } == 1)
        await reminders.choose(.off)
        await reminders.landed()
        #expect(reminders.status == .off)
        #expect(fake.waiting == [])
    }

    @Test(
        "The first choice asks though a refresh overtakes it, and one from before the answer loses",
    )
    func chooseOverRefreshes() async {
        let fake = FakeReminders(.notAsked)
        // The choice's first read, and a refresh begun after it.
        let (first, refresh) = (Hold(), Hold())
        fake.holds.withLock { $0 = [first, refresh] }
        let reminders = reminders(fake)
        let choice = Task { await reminders.choose(.tenMinutes) }
        #expect(await eventually { fake.holds.withLock { $0.count } == 1 })
        let overtaking = Task { await reminders.refresh() }
        #expect(await eventually { fake.holds.withLock { $0.isEmpty } })
        first.letGo()
        await choice.value
        #expect(fake.asks.withLock { $0 } == 1)
        #expect(reminders.status == .on)
        refresh.letGo()
        await overtaking.value
        #expect(reminders.status == .on)
        #expect(reminders.shownLead == .tenMinutes)
    }

    @Test("Refused, it says so and schedules none, until turned on in iOS Settings")
    func refused() async {
        let fake = FakeReminders(.notAsked)
        fake.answer.withLock { $0 = .refused }
        let reminders = reminders(fake)
        await reminders.choose(.tenMinutes)
        await reminders.landed()
        #expect(reminders.status == .refused)
        #expect(reminders.shownLead == .tenMinutes)
        #expect(fake.waiting == [])
        fake.access.withLock { $0 = .allowed }
        await reminders.refresh()
        await reminders.landed()
        #expect(reminders.status == .on)
        #expect(fake.waiting?.count == 1)
        fake.access.withLock { $0 = .refused }
        await reminders.refresh()
        await reminders.landed()
        #expect(fake.waiting == [])
    }

    @Test("A relaunch keeps the choice, and asks nothing on a phone that never was asked")
    func relaunch() async {
        await reminders(FakeReminders(.allowed)).choose(.fiveMinutes)
        let fake = FakeReminders(.notAsked)
        let relaunched = reminders(fake)
        #expect(relaunched.lead == .fiveMinutes)
        await relaunched.refresh()
        await relaunched.landed()
        #expect(relaunched.status == .off)
        // Not picked where none can come.
        #expect(relaunched.shownLead == .off)
        #expect(fake.asks.withLock { $0 } == 0)
        #expect(fake.waiting == [])
    }

    @Test("The same reminders go once, and ones that failed go again")
    func sends() async {
        let fake = FakeReminders(.allowed)
        let reminders = reminders(fake)
        await reminders.choose(.tenMinutes)
        await reminders.landed()
        let sent = fake.sets.withLock { $0.count }
        await reminders.refresh()
        await reminders.landed()
        #expect(fake.sets.withLock { $0.count } == sent)
        fake.failsNext.withLock { $0 = true }
        await reminders.choose(.fiveMinutes)
        await reminders.landed()
        #expect(fake.sets.withLock { $0.count } == sent)
        await reminders.refresh()
        await reminders.landed()
        #expect(fake.sets.withLock { $0.count } == sent + 1)
    }

    @Test("The same workouts coming are not worked into reminders again, unless the send failed")
    func followsOnlyChanges() async {
        let fake = FakeReminders(.allowed)
        var clockReads = 0
        let reminders = WorkoutReminders(client: fake.client, defaults: defaults) {
            clockReads += 1
            return .now
        }
        reminders.follow(upcoming)
        await reminders.choose(.tenMinutes)
        await reminders.landed()
        let before = clockReads
        #expect(before > 0)
        reminders.follow(upcoming)
        #expect(clockReads == before)
        fake.failsNext.withLock { $0 = true }
        await reminders.choose(.fiveMinutes)
        await reminders.landed()
        let sent = fake.sets.withLock { $0.count }
        reminders.follow(upcoming)
        await reminders.landed()
        #expect(fake.sets.withLock { $0.count } == sent + 1)
    }
}
