import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// A finished workout, in the two places it shows: on the workout screen itself from Finish until
/// Done, where each exercise says what was done and what next time asks for, and opened from Log,
/// where each says what was done and how it moved since the last time.
///
/// The list is `FinishedList`'s, every exercise a row of it. A tap on one after Finish opens next
/// time's numbers (`NextTimeSheet`), with its sets under them, each opening a sheet to put it right
/// (`FinishedSetSheet`); in Log, its sets alone (`DoneSets`).
struct FinishedView: View {
    /// Where it shows.
    enum Place: Equatable {
        /// `from` is where the workout's first row was, from the bar down, and `showsName` whether
        /// its name was in sight, as this one's is then from the first.
        case afterFinish(from: CGFloat?, showsName: Bool)
        case log

        fileprivate var showsName: Bool {
            if case .afterFinish(_, true) = self { true } else { false }
        }
    }

    struct Opened: Identifiable {
        let id: FinishedItem.ID
    }

    let session: AppSession
    let id: WorkoutSession.ID
    let place: Place
    /// The workout last finished (`AppSession.finished`), handed over rather than read here: this
    /// view sometimes missed a change that came within its first frames, though the
    /// screen around it was told.
    let finished: FinishedWorkout?
    @Binding var isTitleUnderBar: Bool
    /// Raised to scroll it to its title.
    var toTop = 0

    @State var opened: Opened?
    @Environment(\.scenePhase) private var scenePhase
    @AccessibilityFocusState private var isNameFocused: Bool
    @Environment(\.locale) var locale
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How long the workout is seen finished before Apple's sheet may cover it.
    private static let seenFor: Duration = .seconds(1)

    /// Whether Apple's sheet may come up over it: not over one of its own.
    private var mayAsk: Bool {
        place != .log && scenePhase == .active && session.showsFinishWithWatch && opened == nil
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
        // Right after Finish the workout's own rows, in its order; in Log, what was done, from the
        // workout as it is now, if it still is.
        let finished = place == .log ? nil : finished
        let workout = finished?.workout
            ?? session.listed.first { $0.id == workoutSession.workoutID }
        let items = finished?.items(in: session.exercises)
            ?? workoutSession.items(in: session.exercises, of: workout)
        let changes = place == .log ? changes(in: workoutSession) : [:]
        return FinishedList(
            items,
            links: Set(items.filter(\.joinsNext).map(\.id)),
            undone: Set(items.filter { $0.logged == nil }.map(\.id)),
            from: reduceMotion ? nil : from,
            toTop: toTop,
        ) { hasArrived in
            title(workoutSession, hasArrived: hasArrived)
        } row: { item, isDone in
            row(item, isDone: isDone, finished, changes[item.id.exercise])
        }
        .sheet(item: $opened) { sheet($0, of: items) }
        .onAppear {
            guard place != .log else { return }
            isNameFocused = true
            #if DEBUG
            if LaunchOptions.seedsHeartRate {
                session.take(LaunchOptions.heartRates(of: workoutSession), of: id)
            }
            #endif
        }
    }

    private var from: CGFloat? {
        if case let .afterFinish(from, _) = place { from } else { nil }
    }

    private func changes(in workoutSession: WorkoutSession) -> [Exercise.ID: Change] {
        let exercises = session.log?.exercises(of: workoutSession, in: session.exercises) ?? []
        return Dictionary(exercises.map { ($0.exercise.id, $0.change) }) { first, _ in first }
    }

    /// The workout's name as its own screen has it, and under it, where that has when it is next
    /// and how long it takes, when it was and how long it took.
    private func title(_ workoutSession: WorkoutSession, hasArrived: Bool) -> some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text(LogScreen.name(of: workoutSession))
                .ppScreenTitleFont()
                .foregroundStyle(.pp(.textPrimary))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .marksTitle(underBar: $isTitleUnderBar)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($isNameFocused)
                .accessibilityIdentifier("finished.title")
                .opacity(hasArrived || place.showsName ? 1 : 0)
            DayAndLength(length: workoutSession.minutesText(locale: locale)) {
                FinishedDay(
                    day: place == .log ? workoutSession.dayText(locale: locale) : "Today",
                    spoken: workoutSession.spokenDay(locale: locale),
                )
            }
            .opacity(hasArrived ? 1 : 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Spacing.md)
        .padding(.top, RailRowMetrics.verticalInset)
        .padding(.bottom, Spacing.md)
    }
}
