import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// The screen after a workout, from Finish until Done: the finished workout as Log shows it
/// (`FinishedWorkoutView`), with next time's numbers to set, whether or not an exercise was done
/// as planned.
///
/// It takes the workout's place at once, its name and key where the workout's were, and the rest
/// fades in: fading the two screens into each other dimmed everything behind them and showed
/// each one's text through the other's.
///
/// Done goes to Log through the drawer, where the workout comes in, and is the one way off this
/// screen: the drawer keeps shut (`AppSession.isDrawerLocked`), so ++ isn't here. With VoiceOver,
/// Done goes straight there.
struct FinishedScreen: View {
    let session: AppSession

    @State private var hasArrived = false
    /// Whether an exercise's sheet is up.
    @State private var isExerciseOpen = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    /// How long the page is seen before Apple's sheet may cover it.
    private static let seenFor: Duration = .seconds(1)

    /// Whether Apple's sheet may come up over it: not over an exercise's. Log's prompt isn't here.
    private var mayAsk: Bool {
        scenePhase == .active && session.showsFinishWithWatch && !isExerciseOpen
    }

    var body: some View {
        NavigationStack {
            // Kept by the session through the trip to Log, so what shows never blanks as it goes.
            if let finished = session.finished {
                let workoutSession = finished.workoutSession
                FinishedWorkoutView(
                    session: session,
                    id: workoutSession.id,
                    place: .afterFinish,
                    finished: finished,
                    hasArrived: hasArrived,
                    onExerciseOpen: { isExerciseOpen = $0 },
                )
                .primaryKeyBar(isPresented: true) {
                    Button("Done", action: done)
                }
                .onAppear {
                    withAnimation(.fade) { hasArrived = true }
                    #if DEBUG
                    if LaunchOptions.seedsHeartRate {
                        session.take(
                            LaunchOptions.heartRates(of: workoutSession),
                            of: workoutSession.id,
                        )
                    }
                    #endif
                }
            }
        }
        .task(id: mayAsk) {
            guard mayAsk, await (try? Task.sleep(for: Self.seenFor)) != nil else { return }
            await session.askToAttachHeartRate()
        }
    }

    private func done() {
        guard !voiceOver else {
            session.showLog()
            return
        }
        session.showThroughDrawer(.log, reduceMotion: reduceMotion)
    }
}
