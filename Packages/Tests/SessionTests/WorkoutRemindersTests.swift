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

    @Test("Off until turned on; the first time asks once, and allowed, schedules")
    func chooseAsks() async {
        let fake = FakeReminders(.notAsked)
        let reminders = reminders(fake)
        await reminders.refresh()
        #expect(reminders.status == .off)
        #expect(fake.asks.withLock { $0 } == 0)
        await reminders.choose(true)
        await reminders.landed()
        #expect(reminders.status == .on)
        #expect(fake.waiting?.map(\.body) == ["Push"])
        await reminders.choose(false)
        await reminders.landed()
        #expect(reminders.status == .off)
        #expect(fake.waiting == [])
        await reminders.choose(true)
        #expect(fake.asks.withLock { $0 } == 1)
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
        let choice = Task { await reminders.choose(true) }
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
        #expect(reminders.isShownOn)
    }

    @Test("Refused, it says so and schedules none, until turned on in iOS Settings")
    func refused() async {
        let fake = FakeReminders(.notAsked)
        fake.answer.withLock { $0 = .refused }
        let reminders = reminders(fake)
        await reminders.choose(true)
        await reminders.landed()
        #expect(reminders.status == .refused)
        #expect(!reminders.isShownOn)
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
        await reminders(FakeReminders(.allowed)).choose(true)
        let fake = FakeReminders(.notAsked)
        let relaunched = reminders(fake)
        await relaunched.refresh()
        await relaunched.landed()
        #expect(relaunched.status == .off)
        // Not shown on where none can come.
        #expect(!relaunched.isShownOn)
        #expect(fake.asks.withLock { $0 } == 0)
        #expect(fake.waiting == [])
        fake.access.withLock { $0 = .allowed }
        await relaunched.refresh()
        #expect(relaunched.isShownOn)
    }

    /// The minutes stored alone, as builds before the switch did: 0 was off.
    @Test("A choice stored before the switch reads as it did", arguments: [
        (nil, false, 10),
        (0, false, 10),
        (5, true, 5),
        (10, true, 10),
    ])
    func storedBeforeSwitch(stored: Int?, isOn: Bool, minutes: Int) async {
        if let stored {
            defaults.set(stored, forKey: "reminderLead")
        }
        // A second launch, with nothing chosen since the update, reads the same.
        for _ in 0 ..< 2 {
            let reminders = reminders(FakeReminders(.allowed))
            await reminders.refresh()
            #expect(reminders.isShownOn == isOn)
            #expect(reminders.lead.minutes == minutes)
        }
    }

    @Test("A relaunch keeps the minutes chosen, on or off", arguments: [0, 5, 37, 60])
    func relaunchKeepsMinutes(minutes: Int) async {
        for isOn in [true, false] {
            let chosen = reminders(FakeReminders(.allowed))
            await chosen.choose(true)
            chosen.choose(ReminderLead(minutes: minutes))
            await chosen.choose(isOn)
            let relaunched = reminders(FakeReminders(.allowed))
            await relaunched.refresh()
            #expect(relaunched.isShownOn == isOn)
            #expect(relaunched.lead.minutes == minutes)
        }
    }

    /// What Settings draws, dimmed while they are off.
    @Test("The next reminder is known on, off, and refused, and is nil with no workout coming")
    func next() async throws {
        let fake = FakeReminders(.allowed)
        let reminders = WorkoutReminders(client: fake.client, defaults: defaults)
        #expect(reminders.next == nil)
        reminders.follow(upcoming)
        let off = try #require(reminders.next)
        #expect(off.body == "Push")
        await reminders.choose(true)
        await reminders.landed()
        #expect(reminders.next == off)
        #expect(fake.waiting == [off])
        fake.access.withLock { $0 = .refused }
        await reminders.refresh()
        #expect(reminders.status == .refused)
        #expect(reminders.next == off)
        reminders.follow([])
        #expect(reminders.next == nil)
    }

    @Test(
        "Set for longer before than the next workout is away, the next reminder is the one after's",
    )
    func nextPastTheFirst() {
        let soon = UpcomingWorkout(
            startsAt: .now.addingTimeInterval(30 * 60),
            workoutID: UUID(),
            isNext: true,
            name: "Pull",
            minutes: 45,
        )
        let reminders = reminders(FakeReminders(.allowed))
        reminders.follow([soon] + upcoming)
        #expect(reminders.next?.body == "Pull")
        reminders.choose(ReminderLead(minutes: 60))
        #expect(reminders.next?.body == "Push")
        reminders.choose(ReminderLead(minutes: 5))
        #expect(reminders.next?.body == "Pull")
    }

    @Test("Minutes chosen while a set is being sent go once, as the last of them")
    func rulerSends() async throws {
        let fake = FakeReminders(.allowed)
        let reminders = reminders(fake)
        await reminders.choose(true)
        await reminders.landed()
        let sent = fake.sets.withLock { $0.count }
        for minutes in 11 ... 37 {
            reminders.choose(ReminderLead(minutes: minutes))
        }
        await reminders.landed()
        #expect(fake.sets.withLock { $0.count } == sent + 1)
        let next = try #require(reminders.next)
        #expect(fake.waiting == [next])
        #expect(Calendar.current.date(from: next.at)
            == Calendar.current.dateInterval(
                of: .minute,
                for: upcoming[0].startsAt.addingTimeInterval(-37 * 60),
            )?.start)
    }

    @Test("The same reminders go once, and ones that failed go again")
    func sends() async {
        let fake = FakeReminders(.allowed)
        let reminders = reminders(fake)
        await reminders.choose(true)
        await reminders.landed()
        let sent = fake.sets.withLock { $0.count }
        await reminders.refresh()
        await reminders.landed()
        #expect(fake.sets.withLock { $0.count } == sent)
        fake.failsNext.withLock { $0 = true }
        reminders.choose(ReminderLead(minutes: 5))
        await reminders.landed()
        #expect(fake.sets.withLock { $0.count } == sent)
        await reminders.refresh()
        await reminders.landed()
        #expect(fake.sets.withLock { $0.count } == sent + 1)
    }

    /// Moved off a time and back while it is being sent.
    @Test("A send that fails leaves the same reminders waiting behind it to go")
    func failsAheadOfTheSame() async throws {
        let fake = FakeReminders(.allowed)
        let reminders = reminders(fake)
        await reminders.choose(true)
        await reminders.landed()
        let hold = Hold()
        fake.failsNext.withLock { $0 = true }
        fake.sendHold.withLock { $0 = hold }
        reminders.choose(ReminderLead(minutes: 5))
        #expect(await eventually { fake.sendHold.withLock { $0 == nil } })
        reminders.choose(ReminderLead(minutes: 15))
        reminders.choose(ReminderLead(minutes: 5))
        hold.letGo()
        await reminders.landed()
        let next = try #require(reminders.next)
        #expect(fake.waiting == [next])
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
        await reminders.choose(true)
        await reminders.landed()
        let before = clockReads
        #expect(before > 0)
        reminders.follow(upcoming)
        #expect(clockReads == before)
        fake.failsNext.withLock { $0 = true }
        reminders.choose(ReminderLead(minutes: 5))
        await reminders.landed()
        let sent = fake.sets.withLock { $0.count }
        reminders.follow(upcoming)
        await reminders.landed()
        #expect(fake.sets.withLock { $0.count } == sent + 1)
    }
}
