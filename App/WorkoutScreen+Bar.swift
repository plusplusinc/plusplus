import DesignSystem
import SwiftUI
import WorkoutStore

/// The screen's bar: ++ or a workout's heart rate, the title once it is under the bar, and ••• or
/// a workout's time.
extension WorkoutScreen {
    @ToolbarContentBuilder
    var barItems: some ToolbarContent {
        // As a large title does, the title shows small in the bar once it is under it.
        ToolbarItem(placement: .title) {
            // Always there, faded out rather than taken out: the bar drew its edge effect only
            // while the item had something showing, so the band under the bar came and went
            // with the title, on the frame, and a title taken out went on the frame too.
            smallTitle(shownName)
                .opacity(showsSmallTitle ? 1 : 0)
                .allowsHitTesting(showsSmallTitle)
                .accessibilityShown(showsSmallTitle)
        }
        // Always there, ++ fading out for a workout and the heart rate in from Start,
        // then back after it: the bar put an item in or took it out on the frame. Each draws its
        // own glass, which fades with it: the bar's own stayed as an empty circle.
        let barIsLive = barShowsWorkout
        let timed = session.workoutSession ?? finishedTime ?? endingTime
        ToolbarItem(placement: .topBarLeading) {
            ZStack(alignment: .leading) {
                if !barIsLive, !isPushed, !isFinished {
                    MenuButton(session: session, drawsGlass: true)
                        .transition(.opacity)
                }
                if let timed {
                    LiveWorkoutHeartRate(
                        session: session,
                        live: LiveWorkout(workout: workout, workoutSession: timed),
                        isShown: barIsLive,
                        touches: heartRateTouches,
                        escapes: heartRateEscapes,
                        isCardOpen: isHeartRateOpen,
                    )
                    .opacity(barIsLive ? 1 : 0)
                    // Under a finish's "++" it holds as the time does.
                    .allowsHitTesting(session.workoutSession != nil)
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
                    .opacity(barIsLive || isFinished ? 0 : 1)
                    .allowsHitTesting(timed == nil)
                    .accessibilityShown(timed == nil)
                if let timed {
                    LiveWorkoutTimeKey(workoutSession: timed, isOver: isFinished) {
                        closeHeartRate()
                        togglePause()
                    }
                    .opacity(barIsLive || isFinished ? 1 : 0)
                    // Under a finish's "++" there is nothing to pause, nor to flash.
                    .allowsHitTesting(session.workoutSession != nil)
                    .transition(.opacity)
                }
            }
            .animation(.fade, value: barIsLive)
            .animation(.fade, value: timed == nil)
        }
        // Finished, the time stays, no longer a key.
        .sharedBackgroundVisibility(isFinished ? .hidden : .automatic)
    }

    /// The dialog went with the workout not ended: it stays as it was, paused where End was
    /// tapped. One kept going with after being left open begins the count that waited for the
    /// answer.
    func keepGoing() {
        let wasLeftOpen = session.leftOpen() != nil
        session.keepGoing()
        if wasLeftOpen, phase.isAtRest, case .comingUp = session.situation() {
            settleAtOnce()
        }
    }

    /// Whether the bar draws the workout in progress: its heart rate and
    /// time, and no ++. Held under a finish's
    /// "++", where the store has already ended it, so the bar changes only as the ending plays.
    var barShowsWorkout: Bool {
        !isFinished && (session.workoutSession != nil || phase.isEndBegun)
    }

    /// Whether the title is under the bar. Once finished it is the finished list's to say, from
    /// when that is in its place: the workout's, on its way out, can still report.
    private var showsSmallTitle: Bool {
        isFinished && finishedTitle != .arriving ? finishedTitle == .underBar : isTitleUnderBar
    }

    /// Whether the finished workout's title is under the bar, as its list says.
    var finishedTitleUnderBar: Binding<Bool> {
        Binding { finishedTitle == .underBar } set: { isUnder in
            // It starts in sight only with VoiceOver and with Reduce Motion; else it is on its way
            // under the bar.
            if isUnder || voiceOver || reduceMotion || finishedTitle != .arriving {
                finishedTitle = isUnder ? .underBar : .inSight
            }
        }
    }

    /// The time of the workout finished, as Log has it.
    private var finishedTime: WorkoutSession? {
        isFinished ? session.finished?.workoutSession : nil
    }

    /// The ending workout's time, stopped at End while a finish holds the screen still, so it
    /// stops counting; one left open, at its last set, where Finish ended it. One paused keeps its
    /// pause, so it looks the same.
    private var endingTime: WorkoutSession? {
        guard var ending = phase.endingWorkoutSession else { return nil }
        if phase.isEndBegun, let end = phase.drawnEnd, !ending.isPaused {
            let finished = session.finished?.workoutSession
            ending.endedAt = finished?.id == ending.id ? finished?.endedAt : end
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
            closeHeartRate()
            if isFinished {
                finishedToTop += 1
            }
            withAnimation(.snappy) {
                scrollPosition.scrollTo(edge: .top)
            }
        } label: {
            // A name too long for the room the bar's other items leave wraps to a second line,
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
    /// workout takes, the number its row on the Workouts list reads; none with no exercises, where
    /// the title takes taps across the whole line. It stays the plan's length while the workout
    /// runs. The two scroll away together, and only the name shows in the bar.
    func titleAndLength(suggesting generatedName: String?) -> some View {
        NameAndLength(length: workout.length) {
            EditableTitle(
                text: Binding { workout.name } set: { workout.name = $0 },
                edit: $titleEdit,
                placeholder: WorkoutNamer.unnamed,
                suggestion: generatedName,
                accessibilityLabel: "Workout name",
                accessibilityHint: "Renames the workout.",
            )
            .marksTitle(underBar: $isTitleUnderBar)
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

/// Where the finished workout's title is, against the bar.
enum FinishedTitle {
    /// Not yet where the finished list starts.
    case arriving
    case inSight
    case underBar
}
