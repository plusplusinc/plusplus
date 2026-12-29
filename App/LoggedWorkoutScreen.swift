import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// A finished workout opened from Log: the page Finish leaves (`FinishedView`) under a bar with a
/// back button, its name small there once its own is under it.
///
/// Its next day turns it into the workout where it is, on the workout's own screen, which takes
/// this one's place showing the same page (`PageTurn`) and gives it back the same way. With Reduce
/// Motion one fades out, then the other in; once the workout is deleted there, it fades to this.
struct LoggedWorkoutScreen: View {
    let session: AppSession
    let id: WorkoutSession.ID
    /// The workout its next day opens.
    let workout: OpenWorkoutScreen

    @State private var isTitleUnderBar = false
    /// The most its name takes in the bar: the same on both sides, clear of the back button.
    @State private var titleRoom: CGFloat?
    @State private var scroll = PageScroll()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.weightUnit) private var weightUnit

    var body: some View {
        let isWorkout = session.workoutScreen == .loggedWorkout(id)
        ZStack {
            if isWorkout {
                workout.over(LoggedPage(id: id, scroll: scroll, turns: !reduceMotion))
                    .transition(
                        reduceMotion
                            ? .fadeThrough
                            : .asymmetric(insertion: .identity, removal: .opacity),
                    )
                    .zIndex(1)
            } else {
                page.transition(reduceMotion ? .fadeThrough : .identity)
            }
        }
        .animation(.fade, value: isWorkout)
        .background { Color.pp(.background).ignoresSafeArea() }
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { width in
            titleRoom = max(0, width - 2 * (Spacing.md + Touch.minimum + Spacing.md))
        }
        .navigationBarTitleDisplayMode(.inline)
    }

    private var page: some View {
        let name = session.finishedWorkoutSession(id).map(LogScreen.name) ?? ""
        return ZStack {
            FinishedView(
                session: session,
                id: id,
                isTitleUnderBar: $isTitleUnderBar,
                scroll: scroll,
            )
            .id(reduceMotion ? id : nil)
            .transition(.fadeThrough)
        }
        // Another of the workout's logs, chosen from its day: the stack hands it on without the
        // animation it was chosen with.
        .animation(reduceMotion ? .fade : FinishedMotion.turn, value: id)
        .navigationTitle(name)
        .toolbar {
            ToolbarItem(placement: .principal) {
                ZStack {
                    BarTitle(name, maxWidth: titleRoom)
                        .animation(isTitleUnderBar ? .fadeAfterOut : .fadeOut) {
                            $0.opacity(isTitleUnderBar ? 1 : 0)
                        }
                        .accessibilityHidden(!isTitleUnderBar)
                    WorkoutDay(
                        session: session,
                        log: id,
                        isShown: !isTitleUnderBar,
                        openWorkout: { finished in
                            Task {
                                await session.editWorkout(of: finished, weightUnit: weightUnit)
                            }
                        },
                        openLog: { id in
                            withAnimation(reduceMotion ? .fade : FinishedMotion.turn) {
                                session.openLog(id)
                            }
                        },
                    )
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
        }
    }
}
