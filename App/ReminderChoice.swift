import DesignSystem
import Reminders
import Session
import SwiftUI
import WorkoutStore

/// Reminders' row (`SettingRow`): whether one comes for each workout, and how long before, for
/// every subroutine. Open, the system's switch is at its trailing edge, the time chosen beside it,
/// and under them the next reminder as it will arrive over what sets the time (`ReminderOptions`),
/// dimmed while it is off. iOS asks to allow notifications the first time it is turned on, and only
/// then; refused, the row reads Off with no switch, and opens to a button to iOS Settings.
struct ReminderChoice: View {
    let reminders: WorkoutReminders
    let isOpen: Bool
    let onToggle: () -> Void

    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isRefused = reminders.status == .refused
        let isOn = reminders.isShownOn && !isRefused
        let lead = reminders.lead
        SettingRow(
            "Reminders",
            value: isOn ? Self.title(of: lead) : "Off",
            dial: isRefused ? nil : (Self.title(of: lead), Double(lead.minutes)),
            isOff: !isOn,
            isOn: isRefused ? nil : Binding(get: { reminders.isShownOn }, set: choose),
            isOpen: isOpen,
            onToggle: onToggle,
        ) {
            ReminderOptions(
                next: reminders.next.flatMap(picture),
                isOn: isOn,
                isOpen: isOpen,
                minutes: lead.minutes,
                ruler: .minutes(lead.minutes, range: ReminderLead.range) {
                    reminders.choose(ReminderLead(minutes: $0))
                },
                canDecrease: lead.stepped(by: .down) != nil,
                canIncrease: lead.stepped(by: .up) != nil,
                onStep: { key in
                    lead.stepped(by: StepDirection(key)).map(reminders.choose)
                },
                isRefused: isRefused,
                openSettings: {
                    URL(string: UIApplication.openNotificationSettingsURLString).map { openURL($0) }
                },
            )
        }
    }

    /// Immediate, so the choice is written in the tap's own animation: written a turn later, it was
    /// in none.
    private func choose(_ isOn: Bool) {
        withAnimation(reduceMotion ? nil : .tapChange) {
            _ = Task.immediate { await reminders.choose(isOn) }
        }
    }

    private static func title(of lead: ReminderLead) -> String {
        lead.minutes == 0 ? "At start time" : "\(lead.minutes) min before"
    }

    private func picture(of reminder: Reminder) -> ReminderPicture? {
        Calendar.current.date(from: reminder.at).map { date in
            ReminderPicture(
                title: Self.spaced(reminder.title),
                name: reminder.body,
                time: Self.spaced(
                    date.formatted(.dateTime.weekday(.abbreviated).hour().minute()),
                ),
            )
        }
    }

    /// A whole space before "AM", as `ClockTime` has: the system's narrow one all but closes
    /// beside SF Mono's digits.
    private static func spaced(_ text: String) -> String {
        text.replacing("\u{202F}", with: "\u{A0}")
    }
}
