import DesignSystem
import Reminders
import Session
import SwiftUI
import WorkoutStore

/// What holds for every subroutine, opened from Routine's bar: how long before a workout its
/// reminder comes (`ReminderCard`), and whether the workouts coming are kept in Calendar
/// (`CalendarCard`). iOS asks to allow notifications the first time a reminder is chosen, and only
/// then; refused, the card says so and goes to iOS Settings; so does the card under it, which,
/// once the workouts are in Calendar, opens it. The sheet is as tall as what it holds, growing and
/// shrinking with it.
struct RoutineSheet: View {
    let session: AppSession

    /// Whether the phone can open Calendar, which can be deleted.
    @State private var opensCalendar = false
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        FittingSheet(
            title: "Routine",
            needsEnd: session.reminders.status == .refused || session.calendar.status == .refused
                || session.calendar.save != nil,
        ) {
            VStack(spacing: Spacing.sm) {
                reminder
                calendarCard
            }
        }
        .onChange(of: scenePhase, initial: true) {
            // Answers false unless the scheme is declared, in `Config/Info.plist`.
            opensCalendar = Self.calendarApp(on: .now).map(UIApplication.shared.canOpenURL) ?? false
        }
    }

    // MARK: The reminder

    private var reminder: some View {
        let reminders = session.reminders
        return ReminderCard(
            choices: ReminderLead.allCases.map { lead in
                (lead, lead == .off ? "Off" : "\(lead.rawValue) min before")
            },
            selection: Binding { reminders.shownLead } set: { lead in
                Task { await reminders.choose(lead) }
            },
            isRefused: reminders.status == .refused,
        ) {
            if let settings = URL(string: UIApplication.openNotificationSettingsURLString) {
                openURL(settings)
            }
        }
        .animation(reduceMotion ? nil : .tapChange, value: reminders.shownLead)
        .animation(reduceMotion ? nil : .tapChange, value: reminders.status)
    }

    // MARK: The calendar

    private var calendarCard: some View {
        let calendar = session.calendar
        return CalendarCard(
            isOn: Binding { calendar.isShownOn } set: { isOn in
                Task { await calendar.choose(isOn) }
            },
            detail: calendarDetail,
        )
        .animation(reduceMotion ? nil : .tapChange, value: calendar.status)
        .animation(reduceMotion ? nil : .tapChange, value: calendar.save)
    }

    /// With Calendar deleted, no button that would open it.
    private var calendarDetail: CalendarCard.Detail? {
        if session.calendar.status == .refused {
            return .refused {
                if let settings = URL(string: UIApplication.openSettingsURLString) {
                    openURL(settings)
                }
            }
        }
        switch session.calendar.save {
        case let .saved(name, color, next):
            guard opensCalendar else { return nil }
            let own = Color.Resolved(
                red: Float(color.red),
                green: Float(color.green),
                blue: Float(color.blue),
            )
            return .saved(name: name, color: own) {
                Self.calendarApp(on: next).map { openURL($0) }
            }
        case .failed: return .failed { session.calendar.refresh() }
        case nil: return nil
        }
    }

    /// Calendar on the day of `date`. Apple documents no link into Calendar; this one, seconds
    /// since the reference date, opens it on iOS 27, and can't pick out one calendar.
    private static func calendarApp(on date: Date) -> URL? {
        URL(string: "calshow:\(Int(date.timeIntervalSinceReferenceDate))")
    }
}

#Preview {
    RoutineSheet(session: AppSession(
        workout: Workout(name: "Upper body"),
        store: nil,
        namer: .muscleGroupsOnly,
    ))
}
