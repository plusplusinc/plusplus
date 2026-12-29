import DesignSystem
import Session
import SwiftUI
import WorkoutStore

extension WorkoutScreen {
    /// Under the workout's name: when it is next and how long it takes, at the leading edge
    /// (`nextLine`), and what it needs (`equipmentLine`), at the trailing edge on the same line
    /// where all of it fits there, as a Workouts row sets its equipment to the right, else under
    /// them, as always at the accessibility sizes. `hidesDay` leaves out the day's button, its
    /// room kept, where a finished workout's turns into it (`FinishedHead`).
    @ViewBuilder
    func nextAndEquipment(hidesDay: Bool = false) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            nextLine(hidesDay: hidesDay)
            equipmentLine
        } else {
            BesideOrUnder {
                nextLine(hidesDay: hidesDay)
                equipmentLine
            }
        }
    }

    /// What the workout needs, every piece named, each in a tight rectangle (`Tags`),
    /// wrapping where they must: not capsules, so the day beside them is the one thing there
    /// shaped like a button (decided 2026-12-03). None on a workout that needs nothing.
    @ViewBuilder var equipmentLine: some View {
        let names = session.exercises.equipment
            .names(of: workout.exercises.map(\.exercise).equipment)
        if !names.isEmpty {
            Tags(names)
                .accessibilityIdentifier("workout.equipment")
                .transition(.opacity)
        }
    }

    /// Under the workout's name, the equipment beside it (`nextAndEquipment`): when the workout
    /// comes up next in the routine, as Routine's and Workouts' rows say it
    /// (`WorkoutNext.screenLine(of:)`): "Today" in green, "Thursday", "Next Wednesday", or
    /// "Wednesday, Dec 16" in white, with the day's time once Routine has one set,
    /// "Thursday, 6:00 PM", "Done today" in purple, "Not scheduled" in white, before any day is
    /// chosen too. None on a workout with no exercise yet, which comes in with its first, as the
    /// equipment does, nor while a routine waits for the log. A tap opens a menu (`NextMenu`):
    /// "Add to routine" for one not in the routine's order (`addToRoutine()`), Routine
    /// (`AppSession.goToRoutine(voiceOver:reduceMotion:)`), and Logs, the times it was done
    /// (`openLog(_:)`). It stays through
    /// Start's beats, and once the workout runs, with the
    /// list scrolled past it, the sets done take its place (`setsDone(_:)`) until End's beats
    /// bring it back, a fade if either is in sight; a finish keeps them until the next screen
    /// shows. While it is away it isn't worked out: its room
    /// holds with the words it last had (`keptNextLine`). Right after the day, and after the
    /// sets done, is how long the workout takes, the number its row on the Workouts list reads,
    /// which stays the plan's while the workout runs.
    @ViewBuilder
    private func nextLine(hidesDay: Bool) -> some View {
        if !workout.exercises.isEmpty {
            let line = isNextLineAway ? keptNextLine.line : workedOutNextLine
            let add = session.routine.order.contains(workout.id) ? nil : { addToRoutine() }
            let isShown = phase == .idle && line != nil && !hidesDay
            // Drawn through Start's beats and End's, when the list has it out of sight or is
            // bringing it back; only at rest does it take a tap.
            let isDrawn = !isNextLineAway && line != nil && !hidesDay
            ZStack(alignment: .leading) {
                DayAndLength(length: workout.length) {
                    NextMenu(
                        line?.next ?? .notScheduled,
                        spoken: line?.spoken ?? "",
                        logs: isShown ? session.logRows(of: workout.id, locale: locale) : [],
                        openLog: openLog,
                        openRoutine: {
                            session.goToRoutine(voiceOver: voiceOver, reduceMotion: reduceMotion)
                        },
                        addToRoutine: add,
                    )
                    .opacity(isDrawn ? 1 : 0)
                    .allowsHitTesting(isShown)
                    .accessibilityShown(isShown)
                    .accessibilityIdentifier("workout.next")
                }
                .opacity(isNextLineAway ? 0 : 1)
                .accessibilityShown(!isNextLineAway)
                (isNextLineAway ? setsText : nil).map(setsAndLength)
            }
            .animation(.fade, value: isDrawn)
            .transition(.opacity)
        }
    }

    /// The sets done and the workout's length: both plain words, so on one line they are set
    /// apart as a row's detail is (`SpacedParts`).
    @ViewBuilder private func setsAndLength(_ sets: String) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            DayAndLength(length: workout.length) { setsDone(sets) }
        } else {
            let parts = [sets, workout.length].compactMap(\.self)
            setsDone(SpacedParts.text(parts, stacked: false) ?? sets)
                .accessibilityLabel(parts.joined(separator: ", "))
        }
    }

    /// While a workout runs, in the day's place: how far along it is, "2 of 9 sets"
    /// (`LiveWorkout.setsText(locale:)`), and how long it takes, in plain words, since the menu
    /// has nowhere to go mid-workout and its place left empty read as something missing (Dave,
    /// 2026-12-03).
    private func setsDone(_ words: String) -> some View {
        Text(AttributedString.monoNumbers(words, font: .ppRowDetailNumber))
            .font(.ppRowDetail)
            .foregroundStyle(.pp(.textSecondary))
            .lineLimit(1)
            .accessibilityIdentifier("liveWorkout.setsDone")
    }

    /// Whether the sets done are in the day's place (`LiveWorkoutPhase.showsSetsDone`), so nothing
    /// draws the day.
    private var isNextLineAway: Bool {
        phase.showsSetsDone
    }

    /// The sets done: the running workout's, or, once a finish has ended it in the store, as it
    /// was when Finish came.
    private var setsText: String? {
        (session.workoutSession ?? phase.drawnWorkoutSession).map {
            LiveWorkout(workout: workout, workoutSession: $0).setsText(locale: locale)
        }
    }

    /// The line as the routine reads now, kept for while it is away.
    private var workedOutNextLine: (next: WorkoutRow.Next, spoken: String)? {
        let line = WorkoutNext(session, calendar: .current).screenLine(
            of: workout.id,
            locale: locale,
        )
        keptNextLine.line = line
        return line
    }

    /// Add to routine, staying on the workout (Dave, 2026-12-03): a light impact at the tap,
    /// and once the menu has folded away (`menuGone`) the workout goes last in the order
    /// (`AppSession.addToRoutine(_:)`) and the button's words roll from "Not scheduled" to the day
    /// it now comes up, its capsule resizing with them, which says it took. Its menu then
    /// offers it no more.
    private func addToRoutine() {
        routineAdds += 1
        let id = workout.id
        Task {
            try? await Task.sleep(for: Self.menuGone, tolerance: .zero)
            withAnimation(reduceMotion ? .fade : .roll) {
                session.addToRoutine(id)
            }
        }
    }

    /// From a menu item's tap to the menu having folded back into the line, before the drawer
    /// opens: opened at once, the drawer slid the screen out while the menu's glass still
    /// faded over the equipment. Measured on the simulator, the fold has made 95% of its change
    /// 0.11 s after the tap; a faint trace of its glass lingers to about 0.5 s, under the
    /// drawer's slide.
    static let menuGone: Duration = .milliseconds(250)
}

extension AppSession {
    /// A trip to Routine from a workout's menu, or a finished one's, as Done after a workout takes
    /// to Log (`showThroughDrawer`): once the menu has folded away (`WorkoutScreen.menuGone`), the
    /// drawer opens, its mark slides to Routine, and it closes over Routine. With VoiceOver it goes
    /// straight there, as the drawer's other trips do. On a workout pushed onto Routine, Routine is
    /// under it: this goes back there.
    func goToRoutine(voiceOver: Bool, reduceMotion: Bool) {
        if screen == .routineWorkout {
            popWorkout()
        } else if voiceOver {
            showRoutine()
        } else {
            showThroughDrawer(
                .routine,
                after: WorkoutScreen.menuGone,
                reduceMotion: reduceMotion,
            )
        }
    }
}

/// The workout screen's line under the name as last worked out, read, not observed, so keeping
/// it redraws nothing: while a workout runs, its room holds with these words.
final class KeptNextLine {
    var line: (next: WorkoutRow.Next, spoken: String)?
}
