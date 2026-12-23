import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// The workout being edited, or a new one; the app launches here, except after a finish.
///
/// Every change saves on its own, with no drafts. A new workout is saved once something is put
/// in it, and deleted once it is cleared back to nothing.
struct WorkoutScreen: View {
    // What the `WorkoutScreen+` extensions read is internal, not private, so they can be apart.

    /// The workout as drawn. Written only through `workout`, which saves each change, or as an
    /// exercise's change stored it (`showStored(_:storing:)`).
    @State var shownWorkout: Workout
    /// Which screen the session hands to (`attach()`), so one going leaves the next attached.
    @State var screenID = UUID()
    /// Saves every change, and opens the drawer.
    let session: AppSession
    let namer: WorkoutNamer
    /// Pushed onto the Workouts screen, with a back button where ++ otherwise is: where that
    /// screen shows End's dialog for this one (`askToEnd()`). None at the root.
    let pushedEnd: Binding<EndChoices?>?
    var isPushed: Bool {
        pushedEnd != nil
    }

    /// How high the picker is: half as it opens (`openPicker()`), full once pulled up or once
    /// its search opens.
    @State var pickerDetent: PresentationDetent = .medium
    @State var listEnd = ListEnd()
    @State var scrollPosition = ScrollPosition()
    /// The row just added, holding its place until it can be seen going in.
    @State var arriving: WorkoutExercise.ID?
    /// The row just added, from the add until its entry has played. A view takes taps where it
    /// will end up, not where it's drawn, so while its place opens a tap there, on what is still
    /// drawn there, lands on it; it ignores taps until it has landed.
    @State var entering: WorkoutExercise.ID?
    /// A created row landed, its sheet waiting out `createdHold` (`showCreated()`).
    @State var createdWait: AddArrival?
    /// Whether the list's end, the room it leaves for the floating +, is fully in view.
    @State var isEndInView = true
    /// While an added row's place opens, the list's end stays put on screen: as the content grows
    /// past the visible area, it scrolls in step (`keepEndInView`), at the stage `EndFollow`
    /// names; nil while no place opens, and from Start's press or a move to the next exercise
    /// until an add with no room under the list (`isMakingRoom`).
    @State var endFollow: EndFollow?
    /// Whether the list is being scrolled by hand, which the in-step scroll leaves alone.
    @State var isScrollingByHand = false
    /// Whether the title's field has focus. Any touch outside the title ends the edit.
    @State var isEditingTitle = false
    /// Where the touch down last came, which tells a tap on the list what to do, and the
    /// keyboard a picker waits on (`tappedList(at:)`).
    @State var titleTap = TapPastTitle()
    /// Whether the screen's foot shows the workout as empty: no Start, and the + low. It follows
    /// the exercises, but the first add and the last Remove change it only once their sheet has
    /// gone, so Start and the + are seen rising or going down (`settleFoot(after:)`).
    @State var footShowsEmpty: Bool
    /// Whether the title has scrolled up under the bar, where a small copy of it shows instead.
    @State var isTitleUnderBar = false
    /// How far Start rides down with the rows below the current exercise as it grows at Start.
    @State var startDrop: CGFloat = 0
    /// While the current exercise is scrolled away, which way the key points back to it,
    /// held while a finger is on the list and following the row as the list coasts once it lifts
    /// (`settleWayBack()`); none while it logs.
    @State var keyWayBack: WorkoutKey.WayBack?
    /// The key's logs of a set, each with a medium impact, and of a side, each with a light one.
    @State var setLogs = 0
    @State var sideLogs = 0
    /// The workout's finishes, each popping a "++" off the key on two beats, an impact on each,
    /// held above the screen, which plays the impacts (`finishHaptics(_:)`).
    @Binding var finishBeats: FinishBeats
    /// Whether the dialog asking how to end the workout shows, and the alert asking to delete it.
    @State var isConfirmingEnd = false
    @State var isAskingToDeleteWorkout = false
    /// The scroll in Start's sequence, and how far the list is scrolled.
    @State var scrollBeat = ScrollBeat()
    /// With Reduce Motion, how many times the list has crossfaded into or out of a workout, or
    /// to a deleted exercise's rows gone: each a new view, so the old one fades out as the new
    /// one fades in.
    @State var listChanges = 0
    /// A created exercise being deleted, which Add exercise stops listing on its beat, before
    /// the store takes the delete (`deleteExercise(_:closing:)`).
    @State var leavingExercise: Exercise.ID?
    /// While the list crossfades, when nothing in it animates but its fade.
    @State var isCrossfading = false
    /// Crossfading up to the list's top, how much of the list going out was under the bar, which
    /// is cut away as it fades.
    @State var underBarCut: CGFloat = 0
    /// At Start, how far the list's content is drawn below where it is scrolled to, run down to 0.
    @State var growthLift: CGFloat = 0
    /// The lift as last drawn, mid-animation included, which End takes up from.
    @State var shownLift = ShownLift()
    /// From Start's press until the first exercise has grown, through a move to the next exercise,
    /// and while End shrinks the current one back: room under the list's end, out of sight, so
    /// the list can scroll the row to the top and holds still as rows change height; at Start,
    /// `landingRoomTop` holds the landing. While it is on, the list's end is that room, so an
    /// added row's scroll to the end must not run.
    @State var isMakingRoom = false
    /// Where the first exercise, the current one in a workout, is against the part showing.
    @State var currentPlace: CurrentPlace?
    /// The list's height between the bars, 0 until the list first has one. Read only in actions,
    /// never in `body`, so its writes as the screen lays out don't run the screen again.
    @State var listHeight: CGFloat = 0
    /// Back in a workout after a relaunch, the list opens on the current exercise, once grown.
    @State var opensOnCurrent = false
    /// Counts Start's grows of the first exercise and End's shrinks of the current one, each
    /// changing it on the motion's own animation, so the list knows its rows are mid-motion until
    /// that animation has really ended (`listResizes(_:)`).
    @State var resizes = 0
    /// After the last set, the room to land the current exercise, closing as its row does, the
    /// list's end held where it shows (`keepEndPinned(from:to:)`); its own value, not derived.
    @State var closingRoomTop: CGFloat?
    /// A set logged moving on, drawn done while the phase marks it (`markedSet`).
    @State var markDrawn: DrawnMark?
    /// The pulse that carries the workout from one exercise's node to the next one's.
    @State var railPulse: RailPulse<WorkoutExercise.ID>?
    /// Counts the moves landed on another exercise's node, each with a tick lighter than a log's.
    @State var landings = 0
    /// Counts the rests run to their end, each with a heavy tap, felt with the phone set down;
    /// and the taps on Skip rest, each a new count figure (`RestBlock.figureKey(skips:)`).
    @State var restEnds = 0
    @State var restSkips = 0
    /// An exercise in the finger, which a rest's end waits on (`RowHold`).
    @State var rowHold = RowHold()
    /// A set's beats: "Start in" ending, and the set running out (`WorkoutScreen+Timing`).
    @State var countBeats = CountBeats()
    /// Where the workout is in its sequence: out of one, starting, at rest, showing a set just
    /// logged (`play(_:leadingTo:)`), or ending. Every change to it lands in a transaction the
    /// screen names.
    @State var phase: WorkoutPhase
    /// The timed beats of the sequence playing, Start's, a logged set's, or End's, which End and
    /// the screen going away stop.
    @State var sequence = SequenceTask()
    /// What VoiceOver has been told (`announce(_:due:)`).
    @State var cues = SpokenCues()
    @State var rowFrames = RowFrames()
    @State var keptNextLine = KeptNextLine()
    @State var routineAdds = 0
    @Environment(\.locale) var locale
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) var voiceOver

    /// Shows the workout the session opened. A switch to another gives a new screen.
    init(
        session: AppSession,
        namer: WorkoutNamer,
        finishBeats: Binding<FinishBeats>,
        pushedEnd: Binding<EndChoices?>? = nil,
    ) {
        _finishBeats = finishBeats
        _shownWorkout = State(initialValue: session.opened)
        _opensOnCurrent = State(initialValue: session.workoutSession != nil)
        _phase = State(initialValue: WorkoutPhase(
            resuming: session.workoutSession
                .map { LiveWorkout(workout: session.opened, workoutSession: $0) },
            at: .now,
        ))
        _footShowsEmpty = State(initialValue: session.opened.exercises.isEmpty)
        self.session = session
        self.namer = namer
        self.pushedEnd = pushedEnd
    }

    /// The workout on screen. Every change to it is saved as it is made, and a write that changes
    /// nothing saves nothing, so a workout opened and left alone is never saved. Saved here, not
    /// from an `onChange` of the workout, which SwiftUI skips when the workout changes again in a
    /// frame its action already ran in, losing the last key of a name typed fast. The count
    /// settles at the same write, for the same reason (`settlingPhase(after:)`).
    var workout: Workout {
        get { shownWorkout }
        nonmutating set {
            guard newValue != shownWorkout else { return }
            settlingPhase {
                shownWorkout = newValue
                session.save(newValue)
            }
        }
    }

    /// The name made for the workout from its exercises, which a chosen name hides and which
    /// clearing it brings back. Not stored: made again from the same exercises, it is the same
    /// name, so it is the same after a relaunch.
    private var generatedName: String? {
        namer.name(for: workout.exercises.map(\.exercise), of: workout.id)
    }

    /// The name the workout shows: its chosen one, or else the one made for it.
    var shownName: String? {
        namer.shownName(of: workout)
    }

    var body: some View {
        Group {
            if isPushed {
                screen
            } else {
                NavigationStack { screen }
            }
        }
        // A touch anywhere outside the title, bars included, ends its edit and still acts. The
        // keyboard slides down as on Return, where `.scrollDismissesKeyboard` drops it at once.
        .onTouchDownOutsideTitle(
            onTitle: { titleTap.touchDown(.onTitle) },
            perform: { touchedDownOutsideTitle() },
        )
        .onKeyboardDown(for: $titleTap) { openPicker() }
        .finishing(self)
        .sensoryFeedback(.reached, trigger: landings)
        .sensoryFeedback(.made, trigger: setLogs)
        .sensoryFeedback(.rowPlaced, trigger: routineAdds)
        .sensoryFeedback(.ended, trigger: restEnds)
        .sensoryFeedback(.sideLogged, trigger: sideLogs)
        .sensoryFeedback(.made, trigger: isStarting) { !$0 && $1 }
    }

    private var screen: some View {
        let generatedName = generatedName
        // Read once here, so the rows' closure holds them as values: a list crossfading out keeps
        // drawing its rows with what it had, rather than the workout it is fading into.
        let currentID = currentID
        let shown = shown
        let rows = rowParts(in: shown, current: currentID)
        let tracking = RowTracking(
            isOn: shown != nil || isStarting,
            growing: growingID(in: shown, current: currentID),
        )
        let underBar = underBarCut
        let captionInPlace = captionInPlace(in: shown, current: currentID, rows: rows)
        return ScrollView {
            // One over the other, as a crossfade has them: in the scroll view's own stack, the
            // list coming in and the one going stood one after the other.
            ZStack(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    EditableTitle(
                        text: Binding { workout.name } set: { workout.name = $0 },
                        isEditing: $isEditingTitle,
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
                    nextAndEquipment
                    Rail(
                        workout.exercises,
                        links: workout.joinedToNext,
                        arriving: arriving,
                        current: litID,
                        done: shown?.finishedRows ?? [],
                        isSetHeld: heldSet != nil,
                        pulse: railPulse,
                        restDot: restDotRow,
                        isMoving: isMovingOn,
                        onMove: move,
                        regroup: regroup,
                    ) { item in
                        listRow(
                            item,
                            current: currentID,
                            parts: rows[item.id],
                            in: shown,
                            tracking: tracking,
                        )
                    } end: {
                        FloatingButtonRoom()
                            .onGeometryChange(for: CGFloat.self) {
                                $0.frame(in: .global).minY
                            } action: { listEnd.top = $0 }
                    }
                }
                .padding(.horizontal, Spacing.md)
                // With the floating +'s room above it, so at the end of a long list the last row
                // scrolls clear of the +.
                .padding(.bottom, Spacing.md)
                // In the content, not a margin, so the visible height the row is sized from
                // stays.
                .roomToLand(top: landingRoomTop, fromMark: landsOnMark)
                .roomBelow(isMakingRoom)
                // Outside the rail and the room under the list, which both read it.
                .listResizes(resizes)
                // When the keyboard rises, UIKit scrolls the focused field to sit at least 5pt
                // below the top of the visible area. Starting there keeps the title still. As
                // tall as a row's label inset, so a row's top in the room above is where the list
                // lands it (`landsOnMark`).
                .padding(.top, RailRowMetrics.verticalInset)
                // Inside the lift, so a row's place is where it lies in the content, as a scroll
                // position counts, and not where it is drawn as Start's grow runs the lift down.
                .coordinateSpace(.list)
                .clipShape(TopClip(height: underBar))
                .modifier(GrowthLift(lift: growthLift, shown: shownLift))
                // Crossfading, the changed list comes in already changed: only its fade
                // animates.
                .transaction { transaction in
                    if isCrossfading {
                        transaction.animation = nil
                        transaction.disablesAnimations = true
                    }
                }
                .id(listChanges)
                .transition(.opacity)
            }
            // Outside the list's identity, so the copy going out reads it too.
            .environment(\.captionInPlace, captionInPlace)
            // Outside it too, so a list rebuilt mid-hold reports its own rail's.
            .onPreferenceChange(RailHolding.self) { noteHold($0) }
        }
        .scrollPosition($scrollPosition)
        .railAutoscroll($scrollPosition)
        // Not the whole geometry: its insets settle in several passes of a push's first frame.
        .onScrollGeometryChange(for: ScrollExtent.self, of: ScrollExtent.init) { old, new in
            keepEndInView(from: old, to: new)
            keepEndPinned(from: old, to: new)
        }
        .onScrollPhaseChange { _, phase in
            isScrollingByHand = phase == .interacting || phase == .decelerating
            scrollBeat.phaseChanged(to: phase)
            settleWayBack()
        }
        .onScrollGeometryChange(for: Bool.self, of: Self.endIsInView(of:)) { isEndInView = $1 }
        .onScrollGeometryChange(for: ScrollExtent.self, of: ScrollExtent.init) { old, new in
            scrollBeat.listMoved(to: new, asked: scrollPosition)
            // Back from past the top, where the key's role was held.
            if old.scrolledY < 0, new.scrolledY >= 0 {
                settleWayBack()
            }
        }
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { listHeight = $0 }
        .onGeometryChange(for: CGFloat.self, of: ListEnd.barTop(of:)) { listEnd.barTop = $0 }
        .emptyNote("No exercises", isEmpty: workout.exercises.isEmpty)
        // Alongside the taps of what is in the list, which never reach below its end.
        .simultaneousGesture(SpatialTapGesture(coordinateSpace: .global).onEnded { tap in
            tappedList(at: tap.location)
        })
        .primaryKeyBar(
            isPresented: showsKey,
            face: liveKey.role,
            keepsRoom: keyKeepsRoom,
            finishes: finishBeats.first,
            drop: startDrop,
        ) { role, isOut in
            key(role, isOut: isOut)
        } floating: {
            addButton
        }
        .onAppear { attach() }
        .onChange(of: reduceMotion) { attach() }
        .onDisappear {
            session.detachScreen(screenID)
            stopSequence()
        }
        .modifier(AddExerciseOnArrival(session: session))
        // Cancelled as the screen goes, so the wait never outlives it.
        .task(id: createdWait) { await showCreated() }
        .task(id: restWatch) { await watchRest() }
        .timedSets(self)
        .announcesReturn(self)
        // One row open at a time, closed by a scroll or a tap anywhere else, Start included,
        // so the container holds Start's bar as well as the scroll view.
        .swipeActionsContainer()
        // A shape-style background stops at the keyboard's safe area, which left the
        // window's black behind the keyboard's rounded top corners.
        .background { Color.pp(.background).ignoresSafeArea() }
        .navigationBarTitleDisplayMode(.inline)
        // A workout in progress pushed on the Workouts screen has End where back was, and no
        // back swipe: nothing leaves it until it ends.
        .navigationBarBackButtonHidden(isPushed && barShowsWorkout)
        .sheet(item: addExerciseOpening, content: picker)
        // By item, so the sheet keeps its content as it slides away; by opening, so each opening
        // starts from fresh state (`RowSheet.opening`).
        .sheet(item: Binding { editing } set: {
            if $0 == nil {
                session.closeRowSheet()
            }
        }) { opened in
            rowSheet(opened)
                .id(opened.opening)
        }
        .toolbar { barItems }
    }
}

#Preview {
    WorkoutScreen(
        session: AppSession(workout: Workout(), store: nil, namer: .muscleGroupsOnly),
        namer: .muscleGroupsOnly,
        finishBeats: .constant(FinishBeats()),
    )
}
