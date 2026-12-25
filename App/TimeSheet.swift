import DesignSystem
import Reminders
import Session
import SwiftUI
import WorkoutStore

/// When workouts start, opened from Routine's Time row: None, one time for every training day, or
/// one for each (`TimesCard`), in five-minute steps on the keys and the ruler; and, once there is
/// a time, how long before it a reminder comes (`ReminderCard`). None to a time starts at the one
/// this sheet last had, else at 6:00 PM. Changes take at once, a ruler's as the finger lifts and
/// as it rests, as in the exercise's sheet. iOS asks to allow notifications the first time a
/// reminder is chosen, and only then; refused, the card says so and goes to iOS Settings. The
/// sheet is as tall as what it holds, growing and shrinking with it.
struct TimeSheet: View {
    let session: AppSession

    /// The times as a ruler's drag has them, until it lifts.
    @State private var hold = RulerHold<WorkoutTimes>()
    /// The usual time as None was chosen, for a change of mind.
    @State private var lastUsual: Int?
    @Environment(\.locale) private var locale
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var stored: WorkoutTimes {
        session.weekPlan.times
    }

    private var times: WorkoutTimes {
        hold.shown(stored)
    }

    var body: some View {
        FittingSheet(title: "Time", needsEnd: session.reminders.status == .refused) {
            VStack(spacing: Spacing.sm) {
                TimesCard(choice: choice, lines: lines, onStep: step)
                if times.choice != .none {
                    reminder
                        .transition(.opacity)
                }
            }
        }
        .onChange(of: stored) { hold.landed() }
        // Swiped down while a ruler coasts, or the app left mid-drag: what it shows is written.
        .onDisappear {
            if hold.isMoving {
                rulerMoved(.resting)
            }
        }
        .onReceive(
            NotificationCenter.default
                .publisher(for: UIApplication.willResignActiveNotification),
        ) { _ in
            if hold.isMoving {
                rulerMoved(.coasting)
            }
        }
    }

    // MARK: The times

    private var choice: Binding<TimeChoice> {
        Binding { TimeChoice(times.choice) } set: { choice in
            withAnimation(reduceMotion ? nil : .tapChange) {
                var new = times
                if choice == .none {
                    lastUsual = new.usual
                }
                new.choose(.init(choice), startingAt: lastUsual ?? WorkoutTimes.start)
                change(to: new)
            }
        }
    }

    /// The training days, each at its own time while Variable. One time shows on a line whose
    /// name doesn't, so with no day chosen it still has one.
    private var lines: [SetSteps.Line] {
        let isVariable = times.choice == .variable
        let days = TrainingDay.chosen(session.weekPlan.trainingDays, in: .current)
        guard !isVariable, days.isEmpty else {
            return days.enumerated().map { index, day in
                line(index + 1, named: day.short, spoken: day.name, on: day.weekday)
            }
        }
        return [line(1, named: "", spoken: "", on: nil)]
    }

    private func line(
        _ id: Int,
        named name: String,
        spoken: String,
        on day: Int?,
    ) -> SetSteps.Line {
        let time = day.flatMap(times.time) ?? times.usual ?? WorkoutTimes.start
        let text = WorkoutTimes.text(of: time, locale: locale)
        return SetSteps.Line(
            id: id,
            name: name,
            spokenName: spoken,
            value: text,
            number: Double(time),
            spokenValue: text,
            canDecrease: WorkoutTimes.stepped(time, by: .down) != nil,
            canIncrease: WorkoutTimes.stepped(time, by: .up) != nil,
            ruler: .timeOfDay(time, locale: locale) { set($0, on: day) }
                .onMotionChange(rulerMoved),
        )
    }

    private func step(_ line: SetSteps.Line.ID, _ key: StepKey) {
        let days = TrainingDay.chosen(session.weekPlan.trainingDays, in: .current)
        let day = days.indices.contains(line - 1) ? days[line - 1].weekday : nil
        let time = day.flatMap(times.time) ?? times.usual
        if let next = time.flatMap({ WorkoutTimes.stepped($0, by: StepDirection(key)) }) {
            set(next, on: day)
        }
    }

    /// Sets `day`'s own time while Variable, else the one for all.
    private func set(_ time: Int, on day: Int?) {
        var new = times
        if new.choice == .variable, let day {
            new.set(time, on: day)
        } else {
            new.setUsual(time)
        }
        change(to: new)
    }

    /// Held while a ruler moves, else written at once.
    private func change(to new: WorkoutTimes) {
        if let new = hold.change(new, stored: hold.current(stored)) {
            session.setTimes(new)
        }
    }

    private func rulerMoved(_ motion: RulerMotion) {
        guard let edit = hold.move(motion), edit.to != hold.current(stored) else { return }
        hold.wrote(edit.to, over: stored)
        session.setTimes(edit.to)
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
}

extension TimeChoice {
    fileprivate init(_ choice: WorkoutTimes.Choice) {
        self = switch choice {
        case .none: .none
        case .constant: .constant
        case .variable: .variable
        }
    }
}

extension WorkoutTimes.Choice {
    fileprivate init(_ choice: TimeChoice) {
        self = switch choice {
        case .none: .none
        case .constant: .constant
        case .variable: .variable
        }
    }
}

extension ValueRuler {
    /// A ruler across the day: a tick each five minutes, taller each half hour and tallest,
    /// labeled, each hour, close enough that a few hours show at once.
    fileprivate static func timeOfDay(
        _ time: Int,
        locale: Locale,
        set: @escaping (Int) -> Void,
    ) -> ValueRuler {
        ValueRuler(
            value: Double(time),
            range: Double(WorkoutTimes.range.lowerBound) ... Double(WorkoutTimes.range.upperBound),
            tick: Double(WorkoutTimes.step),
            medium: 30,
            major: 60,
            spacing: 7,
            label: { WorkoutTimes.rulerText(of: Int($0), locale: locale) },
            onChange: { set(Int($0.rounded())) },
        )
    }
}

#Preview {
    TimeSheet(session: AppSession(
        workout: Workout(name: "Upper body"),
        store: nil,
        namer: .muscleGroupsOnly,
    ))
}
