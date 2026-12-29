import DesignSystem
import SwiftUI
import WorkoutStore

/// The screen's bar: ++ or a workout's heart rate, the title once it is under the bar, and ••• or
/// a workout's time, or Done once it is finished.
extension WorkoutScreen {
    @ToolbarContentBuilder
    var barItems: some ToolbarContent {
        // During a workout, the title shows small in the bar once it is under it. Outside one, the
        // day has the room, and the title is pinned under the bar (`pinnedTitle`).
        ToolbarItem(placement: .title) {
            // Always there, faded out rather than taken out: the bar drew its edge effect only
            // while the item had something showing, so the band under the bar came and went
            // with the title, on the frame, and a title taken out went on the frame too.
            smallTitle(logName ?? shownName)
                .animation(showsBarTitle ? .fadeAfterOut : .fadeOut) {
                    $0.opacity(showsBarTitle ? 1 : 0)
                }
                .allowsHitTesting(showsBarTitle)
                .accessibilityShown(showsBarTitle)
                .inBarTitle(
                    screenWidth: barWidths.screen,
                    leading: barWidths.leading,
                    trailing: barWidths.trailing,
                )
        }
        // Always there, ++ fading out for a workout and the heart rate in from Start,
        // then back after it: the bar put an item in or took it out on the frame. Each draws its
        // own glass, which fades with it: the bar's own stayed as an empty circle.
        let barIsLive = barShowsWorkout
        let timed = session.workoutSession ?? endingTime
        ToolbarItem(placement: .topBarLeading) {
            ZStack(alignment: .leading) {
                if !barIsLive, !isPushed, !isPage {
                    MenuButton(session: session, drawsGlass: true)
                        .transition(.opacity)
                }
                if showsOwnBack, !barIsLive {
                    GlassBackButton(action: turnBack)
                        // Pushed, on the frame, where the system's was or will be.
                        .transition(isPushed && page == nil ? .identity : .opacity)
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
            .animation(.fade, value: isPage)
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { barWidths.leading = $0 }
        }
        .sharedBackgroundVisibility(.hidden)
        // One item in one pill of the bar's glass, two buttons side by side: the day, and after it
        // ••• outside a workout or Done after it; during one, its time alone. Taken out, the bar
        // took the item's content out on the frame.
        ToolbarItem(placement: .topBarTrailing) {
            // A log has nothing after its day, which slides over for ••• as it turns into the
            // workout.
            let isLog = isPage && !isFinished && !leavesFinish
            let beside = isLog ? 0 : isPage ? barWidths.done : Touch.minimum
            let width = BarEnd.width(
                day: showsDay ? barWidths.day ?? page?.dayWidth : nil,
                last: barWidths.trailing,
                beside: beside,
            )
            BarEnd(beside: beside, room: barWidths.trailingRoom) {
                ZStack { barDay }
                    .onGeometryChange(for: CGFloat.self, of: \.size.width) { width in
                        // The first is where it starts, not a change.
                        withTransaction(\.disablesAnimations, barWidths.day == nil) {
                            barWidths.day = width
                        }
                    }
                ZStack(alignment: .trailing) {
                    moreMenu
                        // Coming, once the day has mostly slid over for it.
                        .animation(
                            turn != nil && !isPage ? .fade.delay(Motion.fade) : .fade,
                        ) { $0.opacity(barIsLive || isPage ? 0 : 1) }
                        .allowsHitTesting(timed == nil && !isPage)
                        .accessibilityShown(timed == nil && !isPage)
                    if let timed {
                        LiveWorkoutTimeKey(workoutSession: timed) {
                            closeHeartRate()
                            togglePause()
                        }
                        .opacity(barIsLive ? 1 : 0)
                        .accessibilityShown(barIsLive)
                        // Under a finish's "++" there is nothing to pause, nor to flash.
                        .allowsHitTesting(session.workoutSession != nil)
                        .transition(.opacity)
                    }
                    // Kept until the turn is over: without it what faded slid.
                    if isFinished || leavesFinish {
                        Button("Done", action: leaveFinished)
                            .font(.ppRowTitle)
                            .foregroundStyle(.pp(.textPrimary))
                            .buttonStyle(BarItemStyle())
                            .fixedSize()
                            .onGeometryChange(for: CGFloat.self, of: \.size.width) {
                                barWidths.done = $0
                            }
                            .hiddenBehindDrawer()
                            .opacity(isPage ? 1 : 0)
                            .allowsHitTesting(turn == nil)
                            // Once the time has gone, not over it.
                            .transition(.opacity.animation(.fade.delay(Motion.fade)))
                    }
                }
                .animation(.fade, value: barIsLive)
                .animation(.fade, value: timed == nil)
                .animation(.fade, value: isPage)
                .onGeometryChange(for: CGFloat.self, of: \.size.width) {
                    barWidths.trailing = $0
                }
            }
            .animation(reduceMotion ? nil : FinishedMotion.turn, value: isPage)
            .inBarEndItem(
                width: width,
                // Closing up once the day has faded, whose words would stick out of the glass.
                animation: reduceMotion ? nil
                    : turn != nil ? FinishedMotion.turn
                    : showsDay ? .fade : .fadeAfterOut,
            )
        }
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
    var showsSmallTitle: Bool {
        // Turning, the page's title comes to rest in sight.
        guard turn == nil else { return false }
        return isPage && finishedTitle != .arriving
            ? finishedTitle == .underBar : isTitleUnderBar
    }

    /// Whether the small title is in the bar, between a workout's heart rate and its time.
    private var showsBarTitle: Bool {
        showsSmallTitle && barShowsWorkout
    }

    /// The small title under the bar, whose buttons stay as the list scrolls.
    var pinnedTitle: some View {
        let name = logName ?? shownName
        return PinnedTitle(
            name ?? WorkoutNamer.unnamed,
            color: name == nil ? .textSecondary : .textPrimary,
            isShown: showsSmallTitle && !barShowsWorkout,
            action: scrollToTitle,
        )
    }

    private func scrollToTitle() {
        closeHeartRate()
        if isPage {
            finishedToTop += 1
        }
        withAnimation(.snappy) {
            scrollPosition.scrollTo(edge: .top)
        }
    }

    /// What the workout was called at the time of the log in its place.
    private var logName: String? {
        session.logInPlace.flatMap(session.finishedWorkoutSession).map(LogScreen.name)
    }

    /// Whether the finished workout's title is under the bar, as its list says.
    var finishedTitleUnderBar: Binding<Bool> {
        Binding { finishedTitle == .underBar } set: { isUnder in
            finishedTitle = isUnder ? .underBar : .inSight
        }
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
        Menu {
            Button("Delete", systemImage: "trash", role: .destructive) {
                isAskingToDeleteWorkout = true
            }
            .disabled(!session.canDeleteOpen)
        } label: {
            Image(systemName: "ellipsis")
                .font(.ppBarGlyph)
                .foregroundStyle(.pp(.textPrimary))
        }
        .menuStyle(.button)
        .buttonStyle(BarItemStyle(width: Touch.minimum))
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
    /// The title, small in the bar, on up to two lines. As a tap on the status bar does, a tap
    /// brings the title back.
    /// At the accessibility text sizes the bar keeps touches on its title for the large content
    /// viewer, so there the button is reached through VoiceOver only.
    private func smallTitle(_ shownName: String?) -> some View {
        Button(action: scrollToTitle) {
            BarTitle(shownName ?? WorkoutNamer.unnamed)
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
    /// The title at the list's top, across the whole line. It scrolls away with the list, and
    /// shows in the bar.
    func title(suggesting generatedName: String?) -> some View {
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

/// What the bar's title and its trailing end are laid out from: the screen, and the buttons.
struct BarWidths {
    var screen: CGFloat = 0
    var leading: CGFloat = 0
    /// The last button's, without the day.
    var trailing: CGFloat = Touch.minimum
    var done: CGFloat = Touch.minimum
    var day: CGFloat?

    /// What the leading button leaves the day and what is after it.
    var trailingRoom: CGFloat {
        screen - 2 * Spacing.md - leading - BarEnd.gap
    }
}

/// Where the finished workout's title is, against the bar.
enum FinishedTitle {
    /// Not yet where the finished list starts.
    case arriving
    case inSight
    case underBar
}
