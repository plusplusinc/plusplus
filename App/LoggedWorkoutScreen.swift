import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// A finished workout opened from Log: the workout screen's finished state (`FinishedView`) under
/// a bar with a back button, its name small there once its own is under it.
struct LoggedWorkoutScreen: View {
    let session: AppSession
    let id: WorkoutSession.ID

    @State private var isTitleUnderBar = false

    var body: some View {
        let name = session.finishedWorkoutSession(id).map(LogScreen.name) ?? ""
        FinishedView(
            session: session,
            id: id,
            place: .log,
            finished: session.finished,
            isTitleUnderBar: $isTitleUnderBar,
        )
        .background { Color.pp(.background).ignoresSafeArea() }
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(name)
                    .font(.ppInlineTitle)
                    .lineLimit(1)
                    .opacity(isTitleUnderBar ? 1 : 0)
                    .animation(.fade, value: isTitleUnderBar)
                    .accessibilityHidden(!isTitleUnderBar)
            }
        }
    }
}
