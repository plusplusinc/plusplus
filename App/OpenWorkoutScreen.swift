import Session
import SwiftUI
import WorkoutStore

/// The open workout's screen, a fresh one for each workout opened. A view with a body of its own:
/// making the screen reads the workout and its session, for where it opens, which each edit and
/// each set logged changes. Made in the body of the list it is pushed onto, every set drew that
/// whole hidden list again.
struct OpenWorkoutScreen: View {
    let session: AppSession
    let namer: WorkoutNamer
    @Binding var finishBeats: FinishBeats
    var pushedEnd: Binding<EndChoices?>?

    var body: some View {
        // Each workout opened gives a fresh screen: scroll, sheets, and title.
        WorkoutScreen(
            session: session,
            namer: namer,
            finishBeats: $finishBeats,
            pushedEnd: pushedEnd,
        )
        .id(session.current.id)
    }
}

extension View {
    /// Pushes `workout` onto this screen while the session shows it as `pushed`, which the back
    /// button and the back swipe pop. Goes inside the screen's stack; the pushed workout's End
    /// asks from outside it (`endWorkoutDialog(choosing:session:)`).
    ///
    /// `held` takes the list as the push covers it and lets it go as it shows again, a back
    /// swipe's start included: an edit to the workout, unseen here, then draws none of its rows
    /// again (`AppSession.listed(heldWhilePushed:)`).
    func pushes(
        _ workout: OpenWorkoutScreen,
        as pushed: AppSession.Screen,
        holding held: Binding<[Workout]?>,
    ) -> some View {
        let session = workout.session
        return onAppear { held.wrappedValue = nil }
            .onDisappear {
                if session.screen.isPushed {
                    held.wrappedValue = session.listed
                }
            }
            .navigationDestination(isPresented: Binding {
                session.workoutScreen == pushed
            } set: { isPushed in
                if !isPushed {
                    session.popWorkout()
                }
            }) { workout }
    }
}
