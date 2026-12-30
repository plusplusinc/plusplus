import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// A subroutine's name and times, opened from its card on Routine by the name or the times, and
/// about it alone. The Name field reads what the card does: a name typed there, or while none is,
/// the one its time gives, which changes with it; cleared, it shows that one, in gray, and goes
/// back to it. Kept as the field ends editing, the sheet closes, or the app leaves the front.
///
/// Its times are one for every training day, or one for each, picked on its tile, set on a clock's
/// wheel in five-minute steps (`TimeCard`). A time is saved as the wheel settles, or, still
/// turning, as the sheet closes or the app leaves the front, the one it shows then
/// (`WorkoutLauncher` holds off suspension until it is stored); behind the sheet, the card goes to
/// its time's place among the others.
///
/// "Remove subroutine", in red, asks first; the only one offers none. The sheet is as tall as what
/// it holds, growing and shrinking with it.
struct SubroutineSheet: View {
    let session: AppSession
    let id: Subroutine.ID
    /// Closes the sheet and takes the subroutine out, once that is confirmed.
    let onRemove: () -> Void

    /// The name while it is typed; nil until it differs from the card's.
    @State private var typed: String?
    @State private var nameSelection: TextSelection?
    @FocusState private var isNameFocused: Bool
    @State private var isAskingToRemove = false
    /// The day picked on its tile; nil until one is, for the first.
    @State private var pickedDay: Int?
    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var calendar
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var times: WorkoutTimes {
        session.routine[id]?.times ?? WorkoutTimes()
    }

    var body: some View {
        FittingSheet(title: "Customize") {
            VStack(spacing: Spacing.sm) {
                SheetCard {
                    ExerciseNameRow(
                        name: name,
                        selection: $nameSelection,
                        isFocused: $isNameFocused,
                        placeholder: session.routine.timeName(of: id),
                        identifier: "subroutine.name",
                    )
                    .foregroundStyle(.pp(.textPrimary))
                }
                time
                if session.routine.subroutines.count > 1 {
                    remove
                }
            }
        }
        .onChange(of: isNameFocused) {
            if !isNameFocused {
                endNameEdit()
            }
        }
        .onDisappear { endNameEdit() }
        // As the launcher saves a ruler's held value: the notification comes before the scene
        // phase changes.
        .onReceive(
            NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification),
        ) { _ in keepName() }
    }

    // MARK: The name

    private var name: Binding<String> {
        let shown = session.routine.name(of: id)
        return Binding { typed ?? shown } set: { new in
            // The field sets what it has as it takes focus, which types nothing.
            if typed != nil || new != shown {
                typed = new
            }
        }
    }

    private func keepName() {
        if let typed {
            session.rename(id, to: typed)
        }
    }

    private func endNameEdit() {
        keepName()
        typed = nil
    }

    // MARK: The times

    private var time: some View {
        TimeCard(
            choices: [(.constant, "Constant"), (.variable, "Variable")],
            selection: choice,
            days: days.map { day in
                .init(
                    id: day.weekday,
                    short: calendar.shortStandaloneWeekdaySymbols[day.weekday - 1],
                    name: day.name,
                    time: ClockTime(minutes: time(on: day.weekday), locale: locale),
                )
            },
            picked: Binding { day?.weekday } set: { day in
                withAnimation(reduceMotion ? nil : .tapChange) { pickedDay = day }
            },
            wheel: wheel,
        )
    }

    private var choice: Binding<WorkoutTimes.Choice> {
        Binding { times.choice } set: { choice in
            withAnimation(reduceMotion ? nil : .tapChange) {
                var new = times
                new.choice = choice
                session.setTimes(new, in: id)
            }
        }
    }

    /// The training days, each with its own time to set; none but while Variable.
    private var days: [DayToggles.Day] {
        guard times.choice == .variable, let subroutine = session.routine[id] else { return [] }
        return DayToggles.week(in: calendar)
            .filter { subroutine.trainingDays.contains($0.weekday) }
    }

    /// The day the wheel sets; nil for them all.
    private var day: DayToggles.Day? {
        days.first { $0.weekday == pickedDay } ?? days.first
    }

    private var wheel: ClockWheel {
        let day = day?.weekday
        return ClockWheel(
            label: self.day?.name ?? "Every training day",
            minutes: time(on: day),
            step: WorkoutTimes.step,
            locale: locale,
        ) { set($0, on: day) }
    }

    private func time(on day: Int?) -> Int {
        day.map(times.time) ?? times.usual
    }

    /// Sets `day`'s own time, or the one for all: whichever the wheel was for, though another
    /// choice was made before it landed.
    private func set(_ time: Int, on day: Int?) {
        var new = times
        if let day {
            new.set(time, on: day)
        } else {
            new.setUsual(time)
        }
        withAnimation(reduceMotion ? nil : .snappy) { session.setTimes(new, in: id) }
    }

    // MARK: Remove

    private var remove: some View {
        Button(role: .destructive) {
            // The question names it as typed.
            endNameEdit()
            isAskingToRemove = true
        } label: {
            SheetCard { Text("Remove subroutine") }
        }
        .accessibilityIdentifier("subroutine.remove")
        // A centered alert, as Delete exercise's.
        .alert(
            "Remove \(session.routine.name(of: id))?",
            isPresented: $isAskingToRemove,
        ) {
            Button("Cancel", role: .cancel) { }
            Button("Remove subroutine", role: .destructive, action: onRemove)
        } message: {
            Text("Its workouts stay in Workouts.")
        }
    }
}

#Preview {
    let session = AppSession(
        workout: Workout(name: "Upper body"),
        store: nil,
        namer: .muscleGroupsOnly,
    )
    SubroutineSheet(session: session, id: session.routine.first.id) { }
}
