import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// A finished workout, one page wherever it shows: on the workout screen from Finish until Done
/// and from its Logs until back, and opened from Log (`LoggedWorkoutScreen`). Each exercise says
/// what was done and how it moved
/// since the last time, and the day's menu turns the page into the workout itself, where its plan
/// is changed; a workout since deleted leaves none to go to.
///
/// The list is `FinishedList`'s, every exercise a row of it. A tap on one opens its sets
/// (`DoneSets`), each opening a sheet to put it right (`FinishedSetSheet`).
struct FinishedView: View {
    /// How it comes in on the workout's own screen.
    enum Arrival: Equatable {
        /// Right after Finish: its first row from where the workout's was, `from` the bar down,
        /// and its name from the first where the workout's was in sight (`showsName`).
        case finish(from: CGFloat?, showsName: Bool)
        /// Back from the workout at rest, which was `scrolled`.
        case workout(scrolled: CGFloat)
    }

    /// An exercise done, or one only the workout has, as the page turns into it.
    struct Row: Identifiable {
        let id: FinishedItem.Key
        let done: FinishedItem?
        let plan: WorkoutExercise?
    }

    struct Opened: Identifiable {
        let id: FinishedItem.ID
    }

    let session: AppSession
    let id: WorkoutSession.ID
    /// Nil where it is there from the first, as from Log.
    var arrival: Arrival?
    @Binding var isTitleUnderBar: Bool
    /// Raised to scroll it to its title.
    var toTop = 0
    /// How far the page it takes over from was scrolled.
    var scrolled: CGFloat = 0
    /// Where it keeps how far it is scrolled.
    var scroll: PageScroll?
    /// The workout's own line under its name, for the page to turn into, and its name.
    var plan: AnyView?
    var planName: String?
    /// Turning into the workout.
    var isLeaving = false
    /// Called as the way to the workout is tapped, before the workout shows.
    var willEdit: () -> Void = { }

    @State var opened: Opened?
    /// Counts Add to routine's taps, each a light impact: nothing on the page changes with it.
    @State private var routineAdds = 0
    @Environment(\.scenePhase) private var scenePhase
    @AccessibilityFocusState private var isNameFocused: Bool
    @Environment(\.locale) var locale
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
    @Environment(\.weightUnit) private var weightUnit
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    /// How long the workout is seen finished before Apple's sheet may cover it.
    private static let seenFor: Duration = .seconds(1)

    var isJustFinished: Bool {
        if case .finish = arrival { true } else { false }
    }

    /// Whether Apple's sheet may come up over it: not over one of its own.
    private var mayAsk: Bool {
        isJustFinished && !isLeaving && scenePhase == .active && session.showsFinishWithWatch
            && opened == nil && session.logInPlace == nil
    }

    var body: some View {
        // Kept by the session through the trip to Log, so what shows never blanks as it goes.
        if let workoutSession = session.finishedWorkoutSession(id) {
            list(workoutSession)
                .task(id: mayAsk) {
                    guard mayAsk, await (try? Task.sleep(for: Self.seenFor)) != nil
                    else { return }
                    await session.askToAttachHeartRate()
                }
        }
    }

    private func list(_ workoutSession: WorkoutSession) -> some View {
        let workout = session.workout(of: workoutSession)
        let items = workoutSession.items(in: session.exercises, of: workout)
        let changes = changes(in: workoutSession)
        let isFromFinish = isJustFinished && !isLeaving
        let rows = rows(
            items,
            over: isFromFinish ? session.finished?.workout : workout,
            isFromFinish: isFromFinish,
        )
        return FinishedList(
            rows.done,
            plan: rows.plan,
            from: from,
            comesBack: comesBack != nil,
            isLeaving: isLeaving,
            scrolled: comesBack ?? scrolled,
            scroll: scroll,
            toTop: toTop,
        ) { isDone in
            title(workoutSession, workout: workout?.id, isDone: isDone)
        } row: { item, isDone in
            row(item, isDone: isDone, isFromFinish: isFromFinish, changes[item.id.exercise])
        }
        .sheet(item: $opened) { sheet($0, of: items) }
        .sensoryFeedback(.rowPlaced, trigger: routineAdds)
        .onAppear {
            guard isJustFinished else { return }
            isNameFocused = true
            #if DEBUG
            if LaunchOptions.seedsHeartRate {
                session.take(LaunchOptions.heartRates(of: workoutSession), of: id)
            }
            #endif
        }
    }

    private var from: CGFloat? {
        if case let .finish(from, _) = arrival { from } else { nil }
    }

    /// How far the workout it comes back from was scrolled.
    private var comesBack: CGFloat? {
        if case let .workout(scrolled) = arrival { scrolled } else { nil }
    }

    private func changes(in workoutSession: WorkoutSession) -> [Exercise.ID: Change] {
        let exercises = session.log?.exercises(of: workoutSession, in: session.exercises) ?? []
        return Dictionary(exercises.map { ($0.exercise.id, $0.change) }) { first, _ in first }
    }

    /// The workout's name as its own screen has it, and under it, where that has when it is next
    /// and how long it takes, when it was and how long it took.
    private func title(
        _ workoutSession: WorkoutSession,
        workout: Workout.ID?,
        isDone: Bool,
    ) -> some View {
        let name = LogScreen.name(of: workoutSession)
        // Coming from a finish, the page's own head fades in, over rows already there.
        let isPlan = !isDone && (isLeaving || comesBack != nil)
        let showsName = if case .finish(_, showsName: true) = arrival { true } else { false }
        let length = workoutSession.minutesText(locale: locale)
        return VStack(alignment: .leading, spacing: Spacing.md) {
            Text(isPlan ? planName ?? name : name)
                .ppScreenTitleFont()
                .foregroundStyle(.pp(.textPrimary))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .marksTitle(underBar: $isTitleUnderBar)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($isNameFocused)
                .accessibilityIdentifier("finished.title")
                .opacity(isDone || isPlan || showsName ? 1 : 0)
            FinishedHead(isPlan: isPlan) {
                DayAndLength(length: length, isGoing: isPlan) {
                    day(of: workoutSession, workout: workout, isPlan: isPlan)
                }
                // From one log to another.
                .rollsCharacters(on: length, reduceMotion: reduceMotion)
            } plan: {
                plan.map { plan in
                    VStack(alignment: .leading, spacing: Spacing.md) { plan }
                }
            }
            .opacity(isDone || isPlan ? 1 : 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Spacing.md)
        .padding(.top, RailRowMetrics.verticalInset)
        .padding(.bottom, Spacing.md)
    }

    /// The day it was, a button opening the workout's menu, with this log checked; as the page
    /// turns into the workout, that screen's own button, in its words, which are "Done today"
    /// where the menu gives the day after.
    private func day(
        of workoutSession: WorkoutSession,
        workout: Workout.ID?,
        isPlan: Bool,
    ) -> some View {
        let days = WorkoutNext(session, calendar: .current)
        return FinishedDay(
            day: workoutSession.dayText(locale: locale),
            spoken: workoutSession.spokenDay(locale: locale),
            turnsTo: isPlan ? workout
                .flatMap { days.screenLine(of: $0, locale: locale)?.next } : nil,
            menu: workout.map { menu(of: workoutSession, workout: $0, days: days) },
        )
    }

    private func menu(
        of workoutSession: WorkoutSession,
        workout: Workout.ID,
        days: WorkoutNext,
    ) -> WorkoutMenu {
        WorkoutMenu(
            showing: .log(workoutSession.id),
            next: days.afterFinish(of: workout, locale: locale)?.next ?? .notScheduled,
            logs: session.logRows(of: workout, showing: workoutSession.id, locale: locale),
            addToRoutine: session.routine.order.contains(workout) ? nil : {
                routineAdds += 1
                session.addToRoutine(workout)
            },
            openWorkout: {
                willEdit()
                Task { await session.editWorkout(of: workoutSession, weightUnit: weightUnit) }
            },
            openRoutine: {
                session.goToRoutine(voiceOver: voiceOver, reduceMotion: reduceMotion)
            },
            openLog: { id in
                // The same page, its day, its length, and its rows changing where they are.
                withAnimation(reduceMotion ? .fade : FinishedMotion.turn) { session.openLog(id) }
            },
        )
    }
}
