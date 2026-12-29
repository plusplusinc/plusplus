import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// A finished workout opened from Log: the page Finish leaves (`FinishedView`) under a bar with a
/// back button, its name small there once its own is under it.
struct LoggedWorkoutScreen: View {
    let session: AppSession
    let id: WorkoutSession.ID
    /// The workout its next day pushes over it.
    let workout: OpenWorkoutScreen

    @State private var isTitleUnderBar = false
    /// The most its name takes in the bar: the same on both sides, clear of the back button.
    @State private var titleRoom: CGFloat?

    var body: some View {
        let name = session.finishedWorkoutSession(id).map(LogScreen.name) ?? ""
        FinishedView(
            session: session,
            id: id,
            isTitleUnderBar: $isTitleUnderBar,
        )
        .background { Color.pp(.background).ignoresSafeArea() }
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { width in
            titleRoom = max(0, width - 2 * (Spacing.md + Touch.minimum + Spacing.md))
        }
        .navigationDestination(isPresented: Binding {
            session.workoutScreen == .loggedWorkout(id)
        } set: { isPushed in
            if !isPushed {
                session.popWorkout()
            }
        }) { workout }
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                BarTitle(name, maxWidth: titleRoom)
                    .opacity(isTitleUnderBar ? 1 : 0)
                    .animation(.fade, value: isTitleUnderBar)
                    .accessibilityHidden(!isTitleUnderBar)
            }
        }
    }
}
