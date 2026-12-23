import Session
import SwiftUI
import WorkoutStore

/// The open workout's screen, a fresh one for each workout opened. A view with a body of its own:
/// making the screen reads the workout session, for where it opens, which each set logged changes.
/// Made in the body of the list it is pushed onto, every set drew that whole hidden list again.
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
        .id(session.opened.id)
    }
}
