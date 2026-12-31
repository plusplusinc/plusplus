import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// Editing the rows: the sheet's binding, moves, deletes, and adds.
extension WorkoutScreen {
    /// The row whose values are open in a sheet, kept by the session, which keeps it and the
    /// drawer apart.
    var editing: RowSheet? {
        session.rowSheet
    }

    /// The row with this id, bound by id rather than by index, so a sheet still showing it
    /// never reads past the end of the rows once it is deleted.
    func row(_ id: WorkoutExercise.ID) -> Binding<WorkoutExercise>? {
        guard let current = workout.exercises.first(where: { $0.id == id }) else { return nil }
        return Binding {
            workout.exercises.first { $0.id == id } ?? current
        } set: { item in
            workout.update(item)
        }
    }

    /// The rest of `id`'s superset, read and stepped on every member; nil for a plain row.
    func roundSteps(of id: WorkoutExercise.ID) -> RoundSteps? {
        guard workout.isInSuperset(id) else { return nil }
        return RoundSteps(
            spoken: { workout.spokenRestAfterRound(of: id, locale: locale) },
            seconds: { Double(workout.restAfterRound(of: id) ?? 0) },
            canStep: { workout.canStepRestAfterRound(of: id, by: $0) },
            step: { workout.stepRestAfterRound(of: id, by: $0) },
            set: { workout.setRestAfterRound($0, of: id) },
            isAuto: Binding {
                workout.isRoundAuto(of: id)
            } set: { isAuto in
                workout.setRoundAuto(isAuto, of: id)
            },
            change: (workout.exercises.filter { $0.id == id } + workout.partners(of: id))
                .restChange,
            repeats: workout.goesInRounds(id),
        )
    }

    /// Moves a row dropped on the rail, in the rail's transaction, so the order changes as the
    /// card settles into its gap; it saves once, as any change does.
    func move(_ id: WorkoutExercise.ID, to slot: RailSlot<WorkoutExercise.ID>) {
        workout.move(id, to: WorkoutSlot(slot))
    }

    /// Moves a row one place with VoiceOver's Move up or Move down, and says which row it
    /// passed.
    func step(_ id: WorkoutExercise.ID, to slot: WorkoutSlot, wentUp: Bool) {
        closeHeartRate()
        withAnimation(.railChange) {
            _ = workout.move(id, to: slot)
        }
        if let announcement = workout.moveAnnouncement(for: id, wentUp: wentUp) {
            AccessibilityNotification.Announcement(announcement).post()
        }
    }

    /// Removes a row. The last one takes Start down and the + with it after `footDelay`: at once
    /// from a swipe, and from the exercise sheet's Remove once the sheet has gone.
    func delete(_ id: WorkoutExercise.ID, footDelay: Duration = .zero) {
        closeHeartRate()
        withAnimation(.railChange) {
            workout.remove(id)
        }
        settleFoot(after: footDelay)
    }

    /// A row's sheet, its More menu's Customize… pushing the exercise's form inside it. Each
    /// change shows in the workout behind it as it is stored; a Delete there shuts the sheet,
    /// still on the form, and then takes the exercise's rows (`deleteExercise(_:closing:)`).
    @ViewBuilder
    func exerciseSheet(_ opened: RowSheet) -> some View {
        let id = opened.id
        if let item = row(id) {
            ExerciseSheet(
                item: item,
                session: session,
                equipment: session.exercises.equipment
                    .names(of: item.wrappedValue.exercise.equipment),
                partners: workout.partnerNames(of: id),
                parts: workout.sheetParts(of: id),
                rounds: roundSteps(of: id),
                heartRateZones: session.health.heartRateZones,
                customize: {
                    let exercise = item.wrappedValue.exercise.id
                    CustomizeScreen(
                        id: exercise,
                        session: session,
                        namer: namer,
                        onStored: { showStoredWorkout() },
                        onDelete: { await deleteExercise(exercise, closing: .rowSheet) },
                        focusesName: opened.namesIt,
                    )
                },
                onDelete: { delete(id, footDelay: Self.exerciseSheetGone) },
                onJump: live?.offersJump(to: id) == true ? { jump(to: id) } : nil,
                sets: { sheetSets(of: item.wrappedValue) },
                onRulerMotion: { motion in
                    switch motion {
                    case .dragging: session.holdSaves(true)
                    // The value at the lift saves at once; the beat runs on through the coast.
                    case .coasting: session.saveHeld()
                    case .resting: session.holdSaves(false)
                    }
                },
                opensCustomizing: opened.opensCustomizing,
                // Shown as it is stored (`ShownScreen.show`); a note moves no row, so the foot
                // is left to settle as whatever else is under way has it, a Remove's included.
                onNote: { note in
                    let exercise = item.wrappedValue.exercise.id
                    Task {
                        await session.setNote(
                            note,
                            of: exercise,
                            weightUnit: weightUnit,
                        )
                    }
                },
                opensEditingNote: opened.editsNote,
            )
            .task {
                if item.wrappedValue.plan.heartRateTarget != nil {
                    await session.health.refreshHeartRateZones()
                }
            }
        }
    }

    /// Add exercise's sheet. A created exercise is stored before its row is added, so the
    /// workout's save that names it lands after it; then the sheet closes and the row goes in as
    /// a pick's does, even if the sheet was swiped down meanwhile, and once it has landed its own
    /// sheet opens on Customize (`showCreated()`). Its list is narrowed by the open workout's
    /// kept filter (`AppSession.addExerciseFilter`), written there as it changes; each opening
    /// is its own otherwise (`AddExerciseSheet.id`), so search starts empty.
    func picker(_ opening: AddExerciseSheet) -> some View {
        ExercisePicker(
            exercises: leavingExercise.map(session.exercises.removing) ?? session.exercises,
            filter: Bindable(session).addExerciseFilter,
            onPick: addPicked,
            // Full height with search (decided 2026-11-17) and with a filter's tap (decided
            // 2026-11-22), in the tap's own transaction: at medium height the sheet went out of
            // sight under a filter's sheet of chips.
            onExpand: { pickerDetent = .large },
            onCreate: { made, needsName in
                let wasIdle = phase == .idle
                let exercise = await session.create(made)
                // Only this opening: swiped down and opened again meanwhile, the new one stays.
                if session.addExercise?.id == opening.id {
                    session.closeAddExercise()
                }
                add(exercise, created: .init(wasIdle: wasIdle, needsName: needsName))
            },
            deleteMessage: { id in
                DeleteQuestion.message(
                    workoutCount: session.workouts(using: id).count,
                    usedByOpenWorkout: session.openWorkoutUses(id),
                )
            },
            onDelete: { await deleteExercise($0, closing: .nothing) },
            customize: { id, back in
                CustomizeScreen(
                    id: id,
                    session: session,
                    namer: namer,
                    onStored: { showStoredWorkout() },
                    onDelete: { await deleteExercise(id, closing: .pop(back: back)) },
                )
            },
        )
        .id(opening.id)
        // Search in a pushed Customize's Equipment list, as Add exercise's own search.
        .environment(\.expandSheet, SheetExpansion { pickerDetent = .large })
        // A fixed set: one worked out from `pickerDetent` was read from the opening before.
        .presentationDetents([.medium, .large], selection: $pickerDetent)
        .sheetGround(filled: false)
    }

    /// Add exercise, up while the session holds an opening; swiped down, it closes there.
    var addExerciseOpening: Binding<AddExerciseSheet?> {
        Binding { session.addExercise } set: {
            if $0 == nil {
                session.closeAddExercise()
            }
        }
    }

    /// Shuts the picker and adds what was picked there. A second tap while the sheet goes down
    /// keeps the first. One whose delete is confirmed, still listed until its row's beat, adds
    /// nothing.
    func addPicked(_ exercise: Exercise) {
        guard session.addExercise != nil, !session.isDeleting(exercise.id) else { return }
        session.closeAddExercise()
        add(exercise)
    }

    /// Adds a picked or created exercise. Its row takes its place at the rail's end as the sheet
    /// starts down, but enters only where it can be seen, and `addPause` after the list comes to
    /// rest there, so the scroll and the row read one after the other: when everything still
    /// fits, `addPause` after the wait that follows the append, as the sheet finishes its
    /// slide; otherwise once the sheet has gone and a scroll to the end (`.scroll`) has
    /// landed with the row's place and the list's end in view. The scroll waits for the row's
    /// place: asked for while the row went in, it stopped at the end the list had before. Once
    /// Start is pressed, it enters where it is, with no scroll: the end is then Start's room
    /// under the list, out of sight, and a scroll to it took the list off the screen just as
    /// Start went to land on the first exercise. Each beat moves the session's `AddArrival` on
    /// a step; after a Create (`created`), the landed row is held for its sheet (`showCreated()`).
    func add(_ exercise: Exercise, created: AddArrival.Created? = nil) {
        let added = ContinuousClock.now
        let row = session.newRow(of: exercise, weightUnit: weightUnit)
        let arrival = session.beginAdd(of: row.id, created: created)
        arriving = row.id
        entering = row.id
        // Under Start's room or a move's, the row enters where it is (`keepEndInView`).
        endFollow = session.entersWhereItIs(arrival, isMakingRoom: isMakingRoom) ? nil : .waiting
        // The row goes in with no space yet, so nothing moves; its fade, of a row that draws
        // nothing yet, starts the wait for the list's end a moment into the sheet's slide.
        withAnimation(.linear(duration: RailArrival.appendFade)) {
            workout.exercises.append(row)
        }
        settleFoot(after: Self.pickerGone)
        // Beats on deadlines, not this animation's completion, which once never came, and the
        // row stayed arriving for good (`RailArrival`).
        Task {
            // A later add can take over: this row enters with its row (`beginAdd(of:created:)`).
            await RailArrival.play(pausing: Self.addPause) {
                session.isArriving(arrival)
            } reachEnd: {
                await reachEnd(added: added, arrival: arrival)
                session.arrive(arrival, at: .resting)
            } enter: {
                session.arrive(arrival, at: .entering)
                letArrivingEnter()
            } entered: {
                hasEntered(row)
                session.endArrival(arrival)
                if created != nil {
                    createdWait = arrival
                }
            }
        }
    }

    /// After Create, `createdHold` after its row has landed, the row's own sheet comes up, as a
    /// tap on the row brings it, already on Customize: the row is seen landing, then its sheet
    /// rises. Whatever is under way as the hold ends keeps it down, as the arrival's table says
    /// (`AppSession.openCreatedSheet(_:after:isIdle:)`); Start pressed since an idle Create
    /// among them: the sheet rose over the first exercise growing, and the press says the
    /// workout comes first. A Create during a workout still opens it, as a tap on the row there
    /// does. The wait is the screen's own task (`createdWait`), so it ends with the screen.
    func showCreated() async {
        guard let arrival = createdWait else { return }
        await session.openCreatedSheet(arrival, after: Self.createdHold) { phase == .idle }
        if !Task.isCancelled, createdWait?.id == arrival.id {
            createdWait = nil
        }
    }

    /// Once the picker has gone, scrolls the list to its end, the added row's place, and returns
    /// as the scroll lands, unless the end is in view or Start's room is opening, when it returns
    /// at once, the room leaving the in-step scroll off (`keepEndInView`). On deadlines, not the
    /// scroll's
    /// completion or its phase: the phase reported idle only about 0.3 s after the list had
    /// stopped, and the row waited on a still list.
    private func reachEnd(added: ContinuousClock.Instant, arrival: AddArrival) async {
        guard !session.entersWhereItIs(arrival, isMakingRoom: isMakingRoom) else { return }
        endFollow = .ready
        guard !isEndInView else { return }
        try? await Task.sleep(until: added + Self.pickerGone, tolerance: .zero, clock: .continuous)
        session.arrive(arrival, at: .reachingEnd)
        // Start pressed meanwhile: the row enters where it is.
        guard !session.entersWhereItIs(arrival, isMakingRoom: isMakingRoom) else { return }
        withAnimation(.scroll) {
            scrollPosition.scrollTo(edge: .bottom)
        }
        try? await Task.sleep(for: Self.scrollLanding, tolerance: .zero)
    }

    /// From a pick to the picker sheet's dismissal having slid it away, when the scroll to the
    /// list's end starts, so it runs in view, and when the first exercise's Start rises with the
    /// + (`settleFoot(after:)`). Tuned to where the append animation's completion
    /// used to start it, late behind the dismissal: 0.43 to 0.47 s into the sheet's slide.
    static let pickerGone: Duration = .milliseconds(500)

    /// A breath between the list resting at its end, the picker sheet gone, and the added row
    /// showing, so each reads as one thing after the other.
    static let addPause: Duration = .milliseconds(250)

    /// From the scroll's start to its landing, `.scroll`'s length; `addPause` follows it.
    static let scrollLanding: Duration = .seconds(Motion.scroll)

    /// How long a created row rests after landing before its sheet rises: a little past its
    /// node giving up its blue, so the arrival is over before the next thing moves.
    static let createdHold: Duration = .milliseconds(500)

    /// How long a new workout made from the Workouts list's filters rests, once its push has
    /// settled, before its Add exercise rises by itself (`AddExerciseOnArrival`): about 0.9 s
    /// from the push's start.
    static let arrivedHold: Duration = .milliseconds(400)

    /// While an added row's place opens past the visible area, scrolls with it, a frame at a
    /// time, so the list's end stays put on screen as the line grows above it. The place opens
    /// with the list's end in view, so the end is where the scroll stays. Not once Start is
    /// pressed: its room under the list grows the content too, and following that took the
    /// list off the screen, as `add` says. Start's room and a move's turn it off, not only
    /// pause it (`pressStart()`, `add`): left on, it woke as Start's room went, with the landing's
    /// room still under
    /// the list, and scrolled the list into that (Xcode Cloud runs 495 and 499).
    ///
    /// From the place's first growth on (`EndFollow.following`), it follows the end on any
    /// change while short of it, not only on a growth: a growth is reported before the scroll
    /// view has taken it, so a scroll to the new end can stop at the old one, and once a frame's
    /// growth got no scroll at all, every later one stopped short and the list rested short of
    /// its end, the last row under the + (at AX5, 394 against an end at 435). The change a short
    /// scroll makes is followed in turn, to the end the scroll view has by then.
    func keepEndInView(from old: ScrollExtent, to new: ScrollExtent) {
        guard let follow = endFollow, !isMakingRoom, !isScrollingByHand,
              new.endY > new.scrolledY else { return }
        if follow != .following {
            guard new.contentHeight > old.contentHeight else { return }
            if follow == .ready {
                endFollow = .following
            }
        }
        withTransaction(\.disablesAnimations, true) {
            scrollPosition.scrollTo(y: new.endY)
        }
    }

    /// Where the in-step scroll is while an added row's place opens. Until the row is in, the
    /// picker still going and the keyboard with it, and until the place first grows, while
    /// `add` animates the list to its end, the scroll follows only a growth, so changes of the
    /// visible area and that animation run as they are. From the first growth, it follows any
    /// change short of the end.
    enum EndFollow {
        case waiting
        case ready
        case following
    }

    /// Whether the list's end, the room it leaves for the floating +, is in view, below the area
    /// between the bars.
    static func endIsInView(of geometry: ScrollGeometry) -> Bool {
        geometry.contentSize.height
            <= (geometry.scrolledY + geometry.containerSize.height).rounded(.up)
    }

    /// Lets the arriving row enter, in the transaction that times its entry.
    private func letArrivingEnter() {
        var transaction = Transaction()
        transaction.isRailEntry = true
        withTransaction(transaction) {
            arriving = nil
        }
    }

    /// Once `row` has landed it takes taps and VoiceOver reaches it. A later add, its row
    /// arriving, keeps the scroll in step for its own place.
    private func hasEntered(_ row: WorkoutExercise) {
        if arriving == nil {
            endFollow = nil
        }
        if entering == row.id {
            entering = nil
        }
    }
}

/// Opens Add exercise on a new workout made from the Workouts list's filters, once its push has
/// settled and the empty workout has rested `arrivedHold`, so it is seen arrive before the
/// sheet rises; a sheet that rose with the push read as too quick. Timed from UIKit's word that
/// the push is over (`onScreenArrival(_:)`), not from a wait from the push's start, which
/// under load let the sheet rise while the push still slid in. The wait is the screen's task,
/// so leaving before it ends opens nothing (`AppSession.takeAddExerciseOnShow`). Leaving counts
/// from the pop's start, and a finger down as the wait ends opens nothing
/// either: a press of Back pops only as the finger lifts, and a sheet set while it was down
/// came up over the Workouts list as the pop ran.
struct AddExerciseOnArrival: ViewModifier {
    let session: AppSession
    @State private var hasArrived = false
    @State private var fingers = FingerWatch()

    func body(content: Content) -> some View {
        content
            .onScreenArrival { hasArrived = true } leaving: { session.leaveBeforeAddExercise() }
            .watchesFingers(fingers)
            .task(id: hasArrived) {
                guard hasArrived else { return }
                await session.takeAddExerciseOnShow(after: WorkoutScreen.arrivedHold) {
                    fingers.isDown
                }
            }
    }
}
