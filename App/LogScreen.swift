import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// The record of finished workouts: how many there are, a calendar of them under its month's
/// name, and the workouts themselves, newest first. The month, count, and calendar stay put, and
/// the workouts scroll under them. The calendar shows four weeks, two at the accessibility sizes,
/// and goes back to the first workout: it moves to the weeks
/// of the workouts in view as they scroll, and scrolls by hand. "Log" is the bar's own inline
/// title, centered, with ++ leading and the days the calendar shows trailing: "Oct 25 –
/// Nov 21", plain secondary text, not a control.
/// After a finish it opens from Done on the workout finished, through the drawer: the
/// workout just finished comes into the list once the drawer has closed
/// (`bringIn()`). Once a workout has been
/// finished, whenever Apple Health reads as never asked and Log holds a finished workout,
/// Log opens on a green button to sync workouts there (`healthPromptSlot`), until its ×
/// dismisses it for good.
/// Purple marks what is done: the count and the calendar's days. A
/// workout session's row pushes it (`LoggedWorkoutScreen`) with the system push, as a saved workout
/// is pushed on Workouts, its next day turns it into the saved one there, and swiped left it
/// offers Delete, as a saved workout's row does there.
struct LogScreen: View {
    @Bindable var session: AppSession
    let namer: WorkoutNamer
    /// The finishes of a workout pushed onto one here, whose impacts play above this screen.
    @Binding var finishBeats: FinishBeats

    /// The workout session Delete last asked about, kept as the alert goes, so its line keeps the
    /// name and day.
    @State var deleting: WorkoutSession?
    @State var isAskingToDelete = false
    /// Workout sessions whose delete is confirmed, left out of the list from the confirming tap,
    /// before the store has taken the delete.
    @State var leaving: Set<WorkoutSession.ID> = []
    /// The workout just finished, left out of the list until it comes in, a moment after the
    /// drawer has closed over Log (`bringIn()`). Held here, not on the session, so it goes with
    /// the screen and no path can leave the workout missing from Log.
    @State var arriving: WorkoutSession.ID?
    /// Log's empty line and Go to Workouts, faded out: ahead of the first workout ever, which
    /// comes in only once they have gone, and until a deleted last one has gone (`delete(_:)`), so
    /// its text never shows over theirs.
    @State var emptyGivesWay = false
    /// With Reduce Motion, the workout just finished, in the list at its place but not yet faded
    /// in: the rows take their new places at once, and only this one fades (`fadesIn(_:)`).
    @State var fadingIn: WorkoutSession.ID?
    /// The height the workouts scroll in, for an empty Log to fill.
    @State var visibleHeight: CGFloat = 0
    /// The week at the top of the calendar, which a scroll of the calendar or the list moves
    /// (`follow(_:in:)`); nil until then, this week showing last.
    @State var firstWeek: Date?
    /// The workouts in view as last told, for the calendar to follow again when its weeks change.
    @State var inView: [WorkoutSession.ID] = []
    /// Where the workouts are scrolled to: a finish on a workout pushed here takes them to the top,
    /// where it comes in.
    @State var scrolled = ScrollPosition(edge: .top)
    /// What the pushed workout's End asks, from outside the stack.
    @State private var pushedEnd: EndChoices?
    @Environment(\.locale) var locale
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var scenePhase

    /// How long after the drawer has closed over Log a workout just finished comes in.
    static let arrivalDelay = Duration.milliseconds(330)
    /// How long the workout just finished is seen in the list before Apple's sheet may cover it.
    private static let seenFor = Duration.seconds(1)
    /// How long what a delete takes out of the list, on `.snappy`, takes to look gone and what
    /// rises into its room to look still.
    static let leaveTime = Duration.milliseconds(350)

    /// Seeded from the session, so the first frame already leaves a workout just finished out.
    init(session: AppSession, namer: WorkoutNamer, finishBeats: Binding<FinishBeats>) {
        self.session = session
        self.namer = namer
        _finishBeats = finishBeats
        _arriving = State(initialValue: session.justFinished)
    }

    var body: some View {
        let log = session.log?.leavingOut(arriving)
        // Every workout's day is read for these, so once a pass.
        let weeks = log?.weeks(now: now, calendar: calendar)
        return NavigationStack {
            ZStack {
                Color.pp(.background).ignoresSafeArea()
                if let log, let weeks {
                    content(log, weeks: weeks)
                }
            }
            .navigationDestination(item: pushedWorkoutSession) { id in
                LoggedWorkoutScreen(
                    session: session,
                    id: id,
                    workout: OpenWorkoutScreen(
                        session: session,
                        namer: namer,
                        finishBeats: $finishBeats,
                        pushedEnd: $pushedEnd,
                    ),
                )
            }
            .navigationTitle("Log")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    MenuButton(session: session)
                }
            }
        }
        // Outside the stack, as Workouts': centered, with the system's colors.
        // "Delete <name>?", Workouts' words, read here as deleting the workout itself: the title
        // names Log, and the line under it the one time through.
        .alert(
            "Delete from Log?",
            isPresented: $isAskingToDelete,
            presenting: deleting,
        ) { workoutSession in
            Button("Cancel", role: .cancel) { }
            Button("Delete", role: .destructive) { delete(workoutSession.id) }
        } message: { workoutSession in
            let day = workoutSession.dayText(locale: locale, calendar: calendar)
            Text("\(Self.name(of: workoutSession)), \(day)")
        }
        .endWorkoutDialog(choosing: $pushedEnd, session: session)
        .task { await bringIn() }
        .task(id: mayAskToAttach) {
            guard mayAskToAttach, await (try? Task.sleep(for: Self.seenFor)) != nil
            else { return }
            await session.askToAttachHeartRate()
        }
        // One finished on a workout pushed here: Log was under it all along.
        .onChange(of: session.screen) {
            guard session.screen == .log, let coming = session.justFinished else { return }
            arriving = coming
            scrolled.scrollTo(edge: .top)
            Task { await bringIn() }
        }
    }

    /// Whether Apple's sheet about heart rate may come up over Log: once a workout done with the
    /// Watch has come in, with nothing asked here.
    private var mayAskToAttach: Bool {
        session.showsFinishWithWatch && arriving == nil && !isAskingToDelete
            && scenePhase == .active
    }

    /// Reads the log, and brings a workout just finished into the list once the drawer has
    /// closed and `arrivalDelay` has passed: its row opens to its height as it fades in, the rows
    /// under it moving down, the count and today's square following. Log always shows with the
    /// drawer already told to close, so its arrival counts from here.
    ///
    /// The first workout ever finds Log empty: its empty line and Go to Workouts fade out
    /// first, from the drawer having closed, on `.fade`, within `arrivalDelay` so that row comes
    /// in on the same beat as any other; the row comes in once they have gone, where the list's
    /// first row goes. Crossfaded together, the row's text showed over theirs for about a
    /// quarter second.
    private func bringIn() async {
        let start = ContinuousClock.now
        session.takeJustFinished()
        await session.refreshLog()
        guard let coming = arriving else { return }
        let closed = start + DrawerTripMotion.arrival(reduceMotion: reduceMotion)
        var due = closed + Self.arrivalDelay
        // Only for a row that will come in: with a log read missing it, the empty part stays.
        if showsNoWorkoutSessions, session.log?.workoutSession(id: coming) != nil {
            guard await (try? beat(until: closed)) != nil else { return }
            withAnimation(.fade) {
                emptyGivesWay = true
            }
            // A slow read of the log: the row still waits for the fade to end.
            due = max(due, .now + .seconds(Motion.fade))
        }
        guard await (try? beat(until: due)) != nil else { return }
        withAnimation(.snappy) {
            if reduceMotion {
                fadingIn = coming
            }
            arriving = nil
            emptyGivesWay = false
        }
    }

    func askToDelete(_ workoutSession: WorkoutSession) {
        deleting = workoutSession
        isAskingToDelete = true
    }

    /// Takes the row out at once, the rows below closing the gap (with Reduce Motion, once it has
    /// faded, in one step), then deletes the workout session; the log read after it moves the
    /// count and the calendar.
    ///
    /// Its only workout leaves Log empty: its empty line and Go to Workouts fade in only
    /// once the row has faded and, with the Apple Health card going too, the calendar has risen
    /// into its room. Shown as the log was read, they were drawn over both.
    private func delete(_ id: WorkoutSession.ID) {
        emptyGivesWay = true
        withAnimation(reduceMotion ? .afterCardCrossfade : .snappy) {
            _ = leaving.insert(id)
        }
        Task {
            await session.deleteWorkoutSession(id)
            // Gone from the log by now.
            withAnimation(.snappy) {
                _ = leaving.remove(id)
            }
            try? await beat(until: .now + Self.leaveTime)
            withAnimation(.fade) {
                emptyGivesWay = false
            }
        }
    }

    /// Whether Log lists nothing, the workout yet to come in left out.
    private var showsNoWorkoutSessions: Bool {
        session.log?.leavingOut(arriving).workoutSessions.isEmpty == true
    }

    /// The pushed workout session, which the back button and the back swipe pop.
    private var pushedWorkoutSession: Binding<WorkoutSession.ID?> {
        Binding {
            switch session.workoutScreen {
            case let .workoutSession(id), let .loggedWorkout(id): id
            default: nil
            }
        } set: { id in
            if let id {
                session.openWorkoutSession(id)
            } else {
                session.popWorkoutSession()
            }
        }
    }

    func openWorkoutSession(_ id: WorkoutSession.ID) {
        session.openWorkoutSession(id)
    }

    /// Workouts at the root, never pushed onto Log, by way of the drawer: a quick version of
    /// opening it and tapping Workouts (`AppSession.show(_:after:throughDrawer:markWait:)`): it
    /// opens at the ++ button's pace, holds a moment, its mark slides from Log to Workouts, it
    /// holds again, and it closes over Workouts (`DrawerTripMotion`). With VoiceOver it goes
    /// straight there: a drawer passing by unasked reads as noise.
    func goToWorkouts() {
        guard !voiceOver else {
            session.showWorkouts()
            return
        }
        session.showThroughDrawer(.workouts, reduceMotion: reduceMotion)
    }

    /// Today as the session reads it, so a new day redraws Log as it does Routine
    /// (`AppSession.newDay(weightUnit:calendar:)`), and a launch argument's day reaches it too.
    var now: Date {
        session.now()
    }

    var calendar: Calendar {
        .current
    }
}

#Preview {
    LogScreen(
        session: AppSession(
            workout: Workout(name: "Upper body"),
            store: nil,
            namer: .muscleGroupsOnly,
        ),
        namer: .muscleGroupsOnly,
        finishBeats: .constant(FinishBeats()),
    )
}
