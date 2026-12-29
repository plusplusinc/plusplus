import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// A finished workout, one page wherever it shows: on the workout screen
/// from its Logs until back, and opened from Log (`LoggedWorkoutScreen`). Each exercise says
/// what was done and how it moved
/// since the last time, and the day's menu turns the page into the workout itself, where its plan
/// is changed; a workout since deleted leaves none to go to.
///
/// The list is `FinishedList`'s, every exercise a row of it. A tap on one opens its sets
/// (`DoneSets`), each opening a sheet to put it right (`FinishedSetSheet`).
struct FinishedView: View {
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
    /// How far the workout it comes back from was scrolled; nil where it is there from the first,
    /// as from Log.
    var comesBackFrom: CGFloat?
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

    @State var opened: Opened?
    @Environment(\.locale) var locale
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Kept by the session through the trip to Log, so what shows never blanks as it goes.
        if let workoutSession = session.finishedWorkoutSession(id) {
            list(workoutSession)
        }
    }

    private func list(_ workoutSession: WorkoutSession) -> some View {
        let workout = session.workout(of: workoutSession)
        let items = workoutSession.items(in: session.exercises, of: workout)
        let rows = rows(items, over: workout)
        return FinishedList(
            rows.done,
            plan: rows.plan,
            comesBack: comesBackFrom != nil,
            isLeaving: isLeaving,
            scrolled: comesBackFrom ?? scrolled,
            scroll: scroll,
            toTop: toTop,
        ) { isDone in
            title(workoutSession, workout: workout?.id, isDone: isDone)
        } row: { item, isDone in
            row(item, isDone: isDone)
        }
        .sheet(item: $opened) { sheet($0, of: items) }
    }

    /// The workout's name as its own screen has it, and under it, where that has when it is next
    /// and how long it takes, when it was and how long it took.
    private func title(
        _ workoutSession: WorkoutSession,
        workout: Workout.ID?,
        isDone: Bool,
    ) -> some View {
        let name = LogScreen.name(of: workoutSession)
        let isPlan = !isDone
        return VStack(alignment: .leading, spacing: 0) {
            Text(isPlan ? planName ?? name : name)
                .ppScreenTitleFont()
                .foregroundStyle(.pp(.textPrimary))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .marksTitle(underBar: $isTitleUnderBar)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("finished.title")
            FinishedHead(isPlan: isPlan) { plan }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Spacing.md)
        .padding(.top, RailRowMetrics.verticalInset)
        .padding(.bottom, Spacing.md)
    }
}
