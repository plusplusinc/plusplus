import DesignSystem
import Session
import SwiftUI

/// Calendar sync's row (`SettingRow`): whether the workouts coming are kept in Calendar. Open, the
/// system's switch is in its value's place, and under it, once they are found there, the next as
/// its event and a button that opens Calendar on its day (`CalendarOptions`). iOS asks for access
/// as it is turned on; refused, the row reads Off with no switch, and opens to a button to iOS
/// Settings.
struct CalendarChoice: View {
    let calendar: WorkoutCalendar
    /// Whether the phone can open Calendar, which can be deleted: then no button that would.
    let opensCalendar: Bool
    let isOpen: Bool
    let onToggle: () -> Void

    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        SettingRow(
            "Calendar sync",
            value: calendar.isShownOn ? "On" : "Off",
            isOff: !calendar.isShownOn,
            isOn: calendar.status == .refused
                ? nil : Binding(get: { calendar.isShownOn }, set: choose),
            isOpen: isOpen,
            onToggle: onToggle,
        ) {
            CalendarOptions(detail)
        }
    }

    /// Immediate, so what it changes at once is in the tap's own animation, as a reminder's is.
    private func choose(_ isOn: Bool) {
        withAnimation(reduceMotion ? nil : .tapChange) {
            _ = Task.immediate { await calendar.choose(isOn) }
        }
    }

    private var detail: CalendarOptions.Detail? {
        if calendar.status == .refused {
            return .refused {
                if let settings = URL(string: UIApplication.openSettingsURLString) {
                    openURL(settings)
                }
            }
        }
        switch calendar.save {
        case let .saved(name, color, next):
            let own = Color.Resolved(
                red: Float(color.red),
                green: Float(color.green),
                blue: Float(color.blue),
            )
            return .saved(
                next: calendar.next.map {
                    EventPicture(name: $0.title, start: $0.startsAt, end: $0.endsAt, color: own)
                },
                calendar: name,
                color: own,
                open: opensCalendar ? { Self.calendarApp(on: next).map { openURL($0) } } : nil,
            )
        case .failed: return .failed { calendar.refresh() }
        case nil: return nil
        }
    }

    /// Calendar on the day of `date`. Apple documents no link into Calendar; this one, seconds
    /// since the reference date, opens it on iOS 27, and can't pick out one calendar.
    static func calendarApp(on date: Date) -> URL? {
        URL(string: "calshow:\(Int(date.timeIntervalSinceReferenceDate))")
    }
}
