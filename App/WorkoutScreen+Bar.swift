import DesignSystem
import SwiftUI
import WorkoutStore

/// The screen's bar: ++ or End, the title once it is under the bar, and ••• or a workout's time.
extension WorkoutScreen {
    @ToolbarContentBuilder
    var barItems: some ToolbarContent {
        // As a large title does, the title shows small in the bar once it is under it.
        ToolbarItem(placement: .title) {
            // Always there, faded out rather than taken out: the bar drew its edge effect only
            // while the item had something showing, so the band under the bar came and went
            // with the title, on the frame, and a title taken out went on the frame too.
            smallTitle(shownName)
                .opacity(isTitleUnderBar ? 1 : 0)
                .allowsHitTesting(isTitleUnderBar)
                .accessibilityShown(isTitleUnderBar)
        }
        // One item, its key changing in a crossfade: the bar put one in or took one out on
        // the frame.
        let barIsLive = barShowsWorkout
        if barIsLive || !isPushed {
            ToolbarItem(placement: .topBarLeading) {
                ZStack {
                    if barIsLive {
                        EndButton {
                            // Under a finish's "++" the workout has ended: nothing to ask.
                            if session.workoutSession != nil {
                                askToEnd()
                            }
                        }
                        .transition(.opacity)
                    } else {
                        MenuButton(session: session)
                            .transition(.opacity)
                    }
                }
                .animation(.fade, value: barIsLive)
            }
        }
        let timed = session.workoutSession ?? endingTime
        // Its own item, left of the time's and off the glass: it is no button. There all along,
        // as the title is, its room coming and going with the time's.
        ToolbarItem(placement: .topBarTrailing) {
            ZStack {
                if let timed {
                    WorkoutHeartRate(
                        session: session,
                        start: LiveWorkout(workout: workout, workoutSession: timed)
                            .heartRateStart,
                    )
                    .opacity(barIsLive ? 1 : 0)
                    .transition(.opacity)
                }
            }
            .animation(.fade, value: barIsLive)
            .animation(.fade, value: timed == nil)
        }
        .sharedBackgroundVisibility(.hidden)
        // One item, as leading's: ••• outside a workout and its time during one, crossfading
        // inside the time's glass. Taken out, the bar took the item's content out on the frame
        // and only faded its glass. The glass changes size on the frame: it grows at Start
        // before the crossfade, and shrinks at End once the time has faded out.
        ToolbarItem(placement: .topBarTrailing) {
            // Trailing, where ••• sits in its own glass, so it holds still as the glass changes.
            ZStack(alignment: .trailing) {
                // Always there, faded rather than put in or taken out. While the item holds only
                // the menu, the bar draws it as a menu item of its own, ignoring any fade, and
                // swaps the two on the frame: at Start the bar fades its ••• out itself, and at
                // End ••• fades in here while the time still holds the item, so it is whole when
                // the glass shrinks. Taken out, a ••• going faded at the glass's top-left corner,
                // where it sat before the glass grew.
                moreMenu
                    .fixedSize()
                    .opacity(barIsLive ? 0 : 1)
                    .allowsHitTesting(timed == nil)
                    .accessibilityShown(timed == nil)
                if let timed {
                    WorkoutTimeKey(workoutSession: timed, togglePause: togglePause)
                        .opacity(barIsLive ? 1 : 0)
                        // Under a finish's "++" there is nothing to pause, nor to flash.
                        .allowsHitTesting(session.workoutSession != nil)
                        .transition(.opacity)
                }
            }
            .animation(.fade, value: barIsLive)
            .animation(.fade, value: timed == nil)
        }
    }

    /// Pauses the workout and shows End's dialog: this screen's own at the root, and for a workout
    /// pushed on the Workouts screen, that screen's, outside its navigation stack. Inside the
    /// stack, as this screen's own would be there, iOS showed a popover with an arrow.
    private func askToEnd() {
        movingKey { session.askToEnd() }
        if let pushedEnd {
            pushedEnd.wrappedValue = EndChoices(
                finish: finish,
                discard: { _ = end(session.discard) },
                keepGoing: keepGoing,
            )
        } else {
            isConfirmingEnd = true
        }
    }

    /// End's dialog went with the workout not ended: it runs on, where the ask paused it.
    func keepGoing() {
        movingKey { session.keepGoing() }
    }

    /// Whether the bar draws the workout in progress: End and its time. Held under a finish's
    /// "++", where the store has already ended it, so the bar changes only as the ending plays.
    var barShowsWorkout: Bool {
        session.workoutSession != nil || phase.isEndBegun
    }

    /// The ending workout's time, stopped at End while a finish holds the screen still, so it
    /// stops counting. One paused keeps its pause, so it looks the same.
    private var endingTime: WorkoutSession? {
        guard var ending = phase.endingWorkoutSession else { return nil }
        if phase.isEndBegun, let end = phase.drawnEnd, !ending.isPaused {
            ending.endedAt = end
        }
        return ending
    }

    /// •••, the workout's own actions: Delete, red, dimmed while the workout has nothing saved.
    /// It asks first in a centered alert, "Delete <name>?", the name as the title shows it;
    /// confirmed, the session shows Workouts on a new workout (`AppSession.delete(_:)`).
    private var moreMenu: some View {
        Menu("More", systemImage: "ellipsis") {
            Button("Delete", systemImage: "trash", role: .destructive) {
                isAskingToDeleteWorkout = true
            }
            .disabled(!session.canDeleteOpen)
        }
        // Named once: hidden from VoiceOver through a representation, the menu read out its
        // Delete too, "More, Delete".
        .accessibilityLabel("More")
        .accessibilityIdentifier("workout.more")
        .hiddenBehindDrawer()
        .alert(
            "Delete \(shownName ?? WorkoutNamer.unnamed)?",
            isPresented: $isAskingToDeleteWorkout,
        ) {
            Button("Cancel", role: .cancel) { }
            Button("Delete", role: .destructive) {
                let id = session.current.id
                Task { await session.delete(id) }
            }
        }
    }
}

extension WorkoutScreen {
    /// How far the bar's title shrinks once two lines are not enough for it.
    private static let smallTitleShrink = 0.8

    /// The title, small in the bar, on up to two lines. As a tap on the status bar does, a tap
    /// brings the title back.
    /// At the accessibility text sizes the bar keeps touches on its title for the large content
    /// viewer, so there the button is reached through VoiceOver only.
    private func smallTitle(_ shownName: String?) -> some View {
        Button {
            withAnimation(.snappy) {
                scrollPosition.scrollTo(edge: .top)
            }
        } label: {
            // A name too long for the room between End and the time wraps to a second line,
            // its two lines about the same length, and shrinks only if two are not enough.
            BalancedText(
                shownName ?? WorkoutNamer.unnamed,
                lineLimit: 2,
                minimumScaleFactor: Self.smallTitleShrink,
            )
            .font(.ppInlineTitle)
            // Gray only for New workout, as in the title.
            .foregroundStyle(.pp(shownName == nil ? .textSecondary : .textPrimary))
        }
        .buttonStyle(.plain)
        // A heading, as the system's own bar title is.
        .accessibilityAddTraits(.isHeader)
        .accessibilityHint("Scrolls to the top.")
        .hiddenBehindDrawer()
    }
}

/// The workout's name, which the bar and the title show.
extension WorkoutScreen {
    /// The title at the list's top, and on its first line, at the trailing edge, how long the
    /// workout takes, the number its row on the Workouts list reads; none with no exercises,
    /// its room kept so the title never rewraps as it comes. It stays the plan's length while
    /// the workout runs. The two scroll away together, and only the name shows in the bar.
    func titleAndLength(suggesting generatedName: String?) -> some View {
        NameAndLength(length: workout.summary?.length, keepsRoom: true) {
            EditableTitle(
                text: Binding { workout.name } set: { workout.name = $0 },
                edit: $titleEdit,
                placeholder: WorkoutNamer.unnamed,
                suggestion: generatedName,
                accessibilityLabel: "Workout name",
                accessibilityHint: "Renames the workout.",
            )
            .onScrollVisibilityChange(threshold: 0.01) { isVisible in
                // Not while the list is 0 high, as for a pass of its first layout: the
                // title is out of sight there, and taking it ran the screen again in that
                // frame, which SwiftUI logged as a fault per row (`rowSwipe`).
                guard listHeight > 0 else { return }
                // A short fade, so the small title has gone by the time the large one
                // is out from under the bar.
                withAnimation(.fade) {
                    isTitleUnderBar = !isVisible
                }
            }
        }
    }

    /// The name made for the workout from its exercises, which a chosen name hides and which
    /// clearing it brings back. Not stored: made again from the same exercises, it is the same
    /// name, so it is the same after a relaunch.
    var generatedName: String? {
        namer.name(for: workout.exercises.map(\.exercise), of: workout.id)
    }

    /// The name the workout shows: its chosen one, or else the one made for it.
    var shownName: String? {
        namer.shownName(of: workout)
    }
}
