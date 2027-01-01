import DesignSystem
import Session
import SwiftUI
import WorkoutStore

extension WorkoutScreen {
    /// Under the workout's name: what it needs (`equipmentLine`) and, while a workout runs, how
    /// far along it is and how long it takes (`setsAndLength(_:)`), the equipment at the trailing
    /// edge on the same line where all of it fits there, else under it. When the workout is next
    /// is in the bar (`WorkoutDay`), how long it takes heading its menu; a running workout's heart
    /// rate and time take that place.
    @ViewBuilder var underTitle: some View {
        let sets = opensSetsLine ? setsText : nil
        if sets != nil || !equipmentNames.isEmpty {
            headLines(sets)
        }
    }

    @ViewBuilder private func headLines(_ sets: String?) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.md))
            : AnyLayout(BesideOrUnder())
        layout {
            if let sets {
                setsAndLength(sets)
                    .transition(.opacity)
            }
            equipmentLine
        }
    }

    /// How much taller the head gets as Start's grow opens the sets' line, measured, unseen, with
    /// the line in it, so the grow can land the first exercise where it will be (`grow(_:)`).
    var setsLineRoom: some View {
        VStack(alignment: .leading, spacing: 0) {
            headLines(
                LiveWorkout(
                    workout: workout,
                    workoutSession: WorkoutSession(
                        workoutID: workout.id,
                        workoutName: "",
                        startedAt: .distantPast,
                    ),
                ).setsText(locale: locale),
            )
            .onGeometryChange(for: CGFloat.self, of: \.size.height) {
                headRoom.withSets = $0
            }
            let isBare = equipmentNames.isEmpty
            headLines(nil)
                .onGeometryChange(for: CGFloat.self, of: \.size.height) {
                    // With nothing there, the gap under the title opens with the line too.
                    headRoom.atRest = isBare ? -Spacing.md : $0
                }
        }
        .hidden()
    }

    private var equipmentNames: [String] {
        session.exercises.equipment.names(of: drawnWorkout.exercises.map(\.exercise).equipment)
    }

    /// What the workout needs, every piece named, each in a tight rectangle (`Tags`),
    /// wrapping where they must: not capsules, so nothing there reads as a button (decided
    /// 2026-12-03). None on a workout that needs nothing.
    @ViewBuilder var equipmentLine: some View {
        let names = equipmentNames
        if !names.isEmpty {
            Tags(names)
                .accessibilityIdentifier("workout.equipment")
                .transition(.opacity)
        }
    }

    /// Whether the sets' line has its room: from Start's grow, which opens it as it scrolls away,
    /// until End closes it.
    private var opensSetsLine: Bool {
        phase.showsSetsDone || (phase.isOnWayIn && phase != .starting(.pressed))
    }

    /// Whether the bar has the day, not the name or a running workout's time in its place.
    var showsDay: Bool {
        !barShowsWorkout && (isPage || !workout.exercises.isEmpty)
    }

    /// The day in the bar: the workout's, or the finished one's on its page. None on a workout
    /// with no exercise yet, nor while a routine waits for the log, nor while a workout runs.
    @ViewBuilder var barDay: some View {
        if isPage || !workout.exercises.isEmpty {
            let line = phase.showsSetsDone ? keptNextLine.line : workedOutNextLine
            WorkoutDay(
                session: session,
                log: isPage ? pageShown : nil,
                isShown: showsDay && (isPage || line != nil),
                line: line,
                openWorkout: { finished in
                    leavePage()
                    Task { await session.editWorkout(of: finished, weightUnit: weightUnit) }
                },
                openLog: { id in
                    guard isPage else { return openLog(id) }
                    // The same page, its day, its length, and its rows changing where they are.
                    withAnimation(reduceMotion ? .fade : FinishedMotion.turn) {
                        session.openLog(id)
                    }
                },
            )
            .allowsHitTesting(turn == nil && (isPage || phase == .idle))
        }
    }

    /// While a workout runs, how far along it is, "2 of 9 sets"
    /// (`LiveWorkout.setsText(locale:)`), and how long it takes, in plain words, set apart as a
    /// row's detail is (`SpacedParts`): the menu has nowhere to go mid-workout, and with nothing
    /// there it read as something missing (Dave, 2026-12-03).
    private func setsAndLength(_ sets: String) -> some View {
        let parts = [sets, drawnWorkout.length].compactMap(\.self)
        let isStacked = dynamicTypeSize.isAccessibilitySize
        return Text(AttributedString.monoNumbers(
            SpacedParts.text(parts, stacked: isStacked) ?? sets,
            font: .ppRowDetailNumber,
        ))
        .font(.ppRowDetail)
        .foregroundStyle(.pp(.textSecondary))
        .lineLimit(isStacked ? nil : 1)
        .accessibilityLabel(parts.joined(separator: ", "))
        .accessibilityIdentifier("liveWorkout.setsDone")
    }

    /// The sets done: the running workout's, or, once a finish has ended it in the store, as it
    /// was when Finish came.
    private var setsText: String? {
        (session.workoutSession ?? phase.drawnWorkoutSession).map {
            LiveWorkout(workout: workout, workoutSession: $0).setsText(locale: locale)
        }
    }

    /// The line as the routine reads now, kept for while it is away.
    private var workedOutNextLine: WorkoutNext.Line? {
        let line = WorkoutNext(session, openedFrom: session.openedFrom, calendar: .current)
            .screenLine(of: workout.id, locale: locale)
        keptNextLine.line = line
        return line
    }

    /// From a menu item's tap to the menu having folded back into the line, before the drawer
    /// opens: opened at once, the drawer slid the screen out while the menu's glass still
    /// faded over the equipment. Measured on the simulator, the fold has made 95% of its change
    /// 0.11 s after the tap; a faint trace of its glass lingers to about 0.5 s, under the
    /// drawer's slide.
    static let menuGone: Duration = .milliseconds(250)
}

extension AppSession {
    /// A trip to Routine from a workout's menu, or a finished one's, as a finish goes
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
    var line: WorkoutNext.Line?
}

/// How tall the lines under the title are at rest, and with the sets done among them. Read in
/// actions, never in `body`.
final class HeadRoom {
    var atRest: CGFloat = 0
    var withSets: CGFloat = 0

    /// How far the sets' line moves the rows down as it opens.
    var forSets: CGFloat {
        withSets - atRest
    }
}
