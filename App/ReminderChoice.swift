import DesignSystem
import Reminders
import Session
import SwiftUI

/// Reminders' row (`SettingRow`): how long before a workout its reminder comes, for every
/// subroutine. It opens to the next reminder as it will arrive over the choices
/// (`ReminderOptions`). iOS asks to allow notifications the first time one but Off is chosen, and
/// only then; refused, the row reads Off, whatever is chosen, and opens to a button to iOS
/// Settings.
struct ReminderChoice: View {
    let reminders: WorkoutReminders
    let isOpen: Bool
    let onToggle: () -> Void

    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isRefused = reminders.status == .refused
        let lead = isRefused ? .off : reminders.shownLead
        SettingRow(
            "Reminders",
            value: Self.title(of: lead),
            isOff: lead == .off,
            isOpen: isOpen,
            onToggle: onToggle,
        ) {
            ReminderOptions(
                next: reminders.next.flatMap(picture),
                choices: ReminderLead.allCases.map { ($0, Self.title(of: $0)) },
                selection: Binding(get: { reminders.shownLead }, set: choose),
                isRefused: isRefused,
            ) {
                if let settings = URL(string: UIApplication.openNotificationSettingsURLString) {
                    openURL(settings)
                }
            }
        }
    }

    /// Immediate, so the choice is written in the tap's own animation: written a turn later, in
    /// none, the picked part jumped to it, whatever `animation(_:value:)` was over it.
    private func choose(_ lead: ReminderLead) {
        withAnimation(reduceMotion ? nil : .tapChange) {
            _ = Task.immediate { await reminders.choose(lead) }
        }
    }

    private static func title(of lead: ReminderLead) -> String {
        lead == .off ? "Off" : "\(lead.rawValue) min before"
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
