import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// A finished workout, one page wherever it shows: on the workout screen from Finish until Done,
/// and opened from Log (`LoggedWorkoutScreen`). Each exercise says what was done and how it moved
/// since the last time, and when the workout is up next, under the day, goes to the workout
/// itself, where its plan is changed; a workout since deleted leaves none to go to.
///
/// The list is `FinishedList`'s, every exercise a row of it. A tap on one opens its sets
/// (`DoneSets`), each opening a sheet to put it right (`FinishedSetSheet`).
struct FinishedView: View {
    /// How it comes in on the workout's own screen: its first row from where the workout's was,
    /// `from` the bar down, and its name from the first where the workout's was in sight
    /// (`showsName`).
    struct Arrival: Equatable {
        let from: CGFloat?
        let showsName: Bool
    }

    struct Opened: Identifiable {
        let id: FinishedItem.ID
    }

    let session: AppSession
    let id: WorkoutSession.ID
    /// Nil from Log, where it is pushed.
    var arrival: Arrival?
    @Binding var isTitleUnderBar: Bool
    /// Raised to scroll it to its title.
    var toTop = 0
    /// Called as the way to the workout is tapped, before the workout shows.
    var willEdit: () -> Void = { }

    @State var opened: Opened?
    @Environment(\.scenePhase) private var scenePhase
    @AccessibilityFocusState private var isNameFocused: Bool
    @Environment(\.locale) var locale
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
    @Environment(\.weightUnit) private var weightUnit

    /// How long the workout is seen finished before Apple's sheet may cover it.
    private static let seenFor: Duration = .seconds(1)

    /// Whether Apple's sheet may come up over it: not over one of its own.
    private var mayAsk: Bool {
        arrival != nil && scenePhase == .active && session.showsFinishWithWatch && opened == nil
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
        let plans = arrival == nil ? [] : session.finished?.workout.exercises ?? []
        return FinishedList(
            items,
            links: Set(items.filter(\.joinsNext).map(\.id)),
            from: arrival?.from,
            toTop: toTop,
        ) { hasArrived in
            title(workoutSession, workout: workout?.id, hasArrived: hasArrived)
        } row: { item, isDone in
            row(
                item,
                isDone: isDone,
                plan: plans.first { $0.id == item.id.row },
                changes[item.id.exercise],
            )
        }
        .sheet(item: $opened) { sheet($0, of: items) }
        .onAppear {
            guard arrival != nil else { return }
            isNameFocused = true
            #if DEBUG
            if LaunchOptions.seedsHeartRate {
                session.take(LaunchOptions.heartRates(of: workoutSession), of: id)
            }
            #endif
        }
    }

    private func changes(in workoutSession: WorkoutSession) -> [Exercise.ID: Change] {
        let exercises = session.log?.exercises(of: workoutSession, in: session.exercises) ?? []
        return Dictionary(exercises.map { ($0.exercise.id, $0.change) }) { first, _ in first }
    }

    /// The workout's name as its own screen has it, and under it, where that has when it is next
    /// and how long it takes, when it was and how long it took.
    /// Under them, the way to the workout.
    private func title(
        _ workoutSession: WorkoutSession,
        workout: Workout.ID?,
        hasArrived: Bool,
    ) -> some View {
        let next = workout.flatMap {
            WorkoutNext(session, calendar: .current).afterFinish(of: $0, locale: locale)
        }
        return VStack(alignment: .leading, spacing: Spacing.md) {
            Text(LogScreen.name(of: workoutSession))
                .ppScreenTitleFont()
                .foregroundStyle(.pp(.textPrimary))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .marksTitle(underBar: $isTitleUnderBar)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($isNameFocused)
                .accessibilityIdentifier("finished.title")
                .opacity(hasArrived || arrival?.showsName == true ? 1 : 0)
            VStack(alignment: .leading, spacing: Spacing.sm) {
                DayAndLength(length: workoutSession.minutesText(locale: locale)) {
                    FinishedDay(
                        day: workoutSession.dayText(locale: locale),
                        spoken: workoutSession.spokenDay(locale: locale),
                    )
                }
                if let next {
                    NextUpButton(next.next, spoken: "Next up: \(next.spoken)") {
                        willEdit()
                        Task {
                            await session.editWorkout(of: workoutSession, weightUnit: weightUnit)
                        }
                    }
                }
            }
            .opacity(hasArrived ? 1 : 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Spacing.md)
        .padding(.top, RailRowMetrics.verticalInset)
        .padding(.bottom, Spacing.md)
    }
}
