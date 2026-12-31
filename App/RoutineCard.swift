import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// A subroutine on Routine, in its card (`SubroutineCard`), under its name
/// (`Routine.name(of:)`): its days, each tap the system switch's light impact, with
/// their times under them, and its workouts, one row a workout (`SubroutineRow`), the one next on
/// top (`Subroutine.rows(finishes:now:calendar:)`): with Shuffle off, the loop's order from it,
/// around, the one done last at the bottom; a row dragged to the top is next until a workout is
/// finished, and a drop that leaves the top alone keeps it next, so no row moves once dropped;
/// with Shuffle on, each by when it next comes up, one done today at the bottom reading "Done
/// today" (`WorkoutNext`). Shuffle is in the card's menu from three workouts; two take turns and
/// drag, as with it off, and a third brings it back as it was left (`Subroutine.inEffect`). Turning
/// it on shuffles the rows onto a fresh draw, and off moves them back to the loop's order
/// (`choose(_:)`).
///
/// With a day chosen, each row's last line says when it comes up (`WorkoutNext`): the one up
/// "Today" in green, missed or not, the rest the day in gray ("Thursday", "Next Wednesday",
/// "Wednesday, Dec 16", as `UpNext.dayWords` words it); VoiceOver hears "Up next, since Tuesday"
/// or "Up Thursday". A day's tap changes the lines on `.quickChange`, the circle's own pace; the
/// first day chosen or the last cleared opens or closes the lines' room, and the times', as they
/// fade, on the same.
///
/// While Shuffle is off, each row has a grip, the sign that it moves (`SubroutineRow`), but for a
/// workout alone in the only subroutine, which has nowhere to go: a hold there does nothing.
///
/// A row tapped pushes its workout on the workout screen, back returning here, as a Workouts row
/// does there. A row held anywhere lifts and drags to a new place in its card as an exercise does
/// on the workout screen (`ReorderStack`), or into another subroutine's (`Routine.move`), the
/// page scrolling under it at the screen's edges, and lets go without opening. Over a subroutine
/// that has the workout already no gap opens, and it goes back; over one with Shuffle on, the
/// gap opens under the last row, and the shuffle deals its place (`Subroutine.taking(_:)`).
/// While its own card's Shuffle is on, the order does nothing, so a hold moves nothing.
/// VoiceOver reads a row as a button that opens the workout and moves it with Move up and Move
/// down, saying which workout it passed, and, for each subroutine that would take it, "Move to"
/// that one, saying "Moved to" it (`RoutineScreen.move(_:from:to:)`), by its name and, where two
/// would read alike, its card's number too (`Routine.spokenName(of:among:)`). Swiped left it shows
/// a gray Remove, as the workout stays in Workouts: tapped, the row fades out quickly and what is
/// below closes the gap on `.snappy`, as a Workouts row's delete does.
struct RoutineCard: View {
    let session: AppSession
    let namer: WorkoutNamer
    let subroutine: Subroutine
    /// Given, not read here: deleted, its card still shows it as it goes.
    let name: String
    /// The saved workouts, for the rows.
    let workouts: [Workout.ID: Workout]
    /// The page's drag, which a hold on a row starts.
    let drag: ReorderDrag<Subroutine.ID, Workout.ID>
    /// An added row's way in, which the page scrolls for.
    let arrival: RowArrival<RoutineScreen.RowID, ClosedRange<CGFloat>>
    let scrollToArrival: (ClosedRange<CGFloat>) -> ContinuousClock.Instant?
    /// Moves a workout to another subroutine, for VoiceOver.
    let move: (Workout.ID, Subroutine.ID) -> Void
    let addWorkout: () -> Void
    /// Opens its times to set.
    let setTime: () -> Void
    let rename: () -> Void
    /// Nil for the only subroutine, which stays.
    let delete: (() -> Void)?

    /// Shuffle's turn on or off (`choose(_:)`).
    @State private var shuffleTurn = OrderTurn<Subroutine.Ordering>()
    @Environment(\.locale) private var locale
    @Environment(\.weightUnit) private var weightUnit
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let calendar = Calendar.current
        let outlook = session.outlook(of: subroutine)
        let next = WorkoutNext(outlook, of: subroutine, now: session.now(), calendar: calendar)
        let ordered = outlook.rows.compactMap { workouts[$0] }
        let row = arrival.arriving
        let arriving = row?.subroutine == subroutine.id ? row?.workout : nil
        // A row waiting to enter counts only as it enters.
        let shownCount = ordered.count { $0.id != arriving }
        // Two or more leave one behind; of one or none, the drag says whether a row or its gap
        // shows, read only then so its moves don't draw every card.
        let hasRows = shownCount > 1 || drag.placeCount(
            of: ordered.map(\.id).filter { $0 != arriving },
            in: subroutine.id,
        ) > 0
        SubroutineCard(
            name,
            days: DayToggles.week(in: calendar),
            chosen: subroutine.trainingDays,
            today: calendar.component(.weekday, from: session.now()),
            times: subroutine.trainingDays.reduce(into: [:]) { times, day in
                times[day] = ClockTime(minutes: subroutine.times.time(on: day), locale: locale)
            },
            shuffle: shownCount < Subroutine.fewestShuffled ? nil : Binding(
                get: { (shuffleTurn.shown ?? subroutine.ordering) == .shuffle },
                set: { choose($0 ? .shuffle : .loop) },
            ),
            toggleDay: { day in
                // The rows' day lines change, and their room opens or closes, as quickly as the
                // circle fills.
                withAnimation(reduceMotion ? nil : .quickChange) {
                    session.toggleTrainingDay(day, in: subroutine.id)
                }
            },
            hasRows: hasRows,
            setTime: setTime,
            rename: rename,
            delete: delete,
            addWorkout: addWorkout,
            rows: { rows(ordered, shownCount: shownCount, next: next, arriving: arriving) },
        )
        // The card gone, or covered by a push.
        .onDisappear { shuffleTurn.finish(choosing: take) }
    }

    private func rows(
        _ ordered: [Workout],
        shownCount: Int,
        next: WorkoutNext,
        arriving: Workout.ID?,
    ) -> some View {
        // The only subroutine is the one with no `delete`: there, the first workout's grip comes
        // as a second enters. Read so, not from the routine, a deleted card's row keeps its grip
        // as the card goes.
        let isMovable = !shuffleTurn.isPlaying
            && subroutine.rowsMove(showing: shownCount, besideOthers: delete != nil)
        let places = Dictionary(
            ordered.enumerated().map { ($1.id, $0) },
            uniquingKeysWith: { $1 },
        )
        // With Reduce Motion, a new order from Shuffle crossfades in its place: the stacks
        // overlap as one goes and the other comes.
        return ZStack {
            ReorderStack(
                ordered,
                id: subroutine.id,
                drag: drag,
                isMovable: isMovable,
                isRearranging: shuffleTurn.isMoving,
                arriving: arriving,
                onMove: reorder,
                row: { workout in
                    let place = places[workout.id] ?? 0
                    actions(
                        on: RoutineRow(
                            workout: workout,
                            name: namer.listedName(of: workout),
                            place: isMovable ? place + 1 : nil,
                            next: next,
                        ),
                        of: workout.id,
                        at: place,
                        in: isMovable ? ordered : [],
                    )
                    // Sendable: it takes the arriving row's id, not the card's state.
                    .onGeometryChange(for: ClosedRange<CGFloat>?.self) {
                        guard workout.id == arriving else { return nil }
                        let room = $0.frame(in: .named(RoutineScreen.pageSpace))
                        return room.minY ... room.maxY
                    } action: { place in
                        if let place {
                            let row = RoutineScreen.RowID(
                                workout: workout.id,
                                subroutine: subroutine.id,
                            )
                            arrival.measured(place, of: row, scroll: scrollToArrival)
                        }
                    }
                },
            )
            .id(reduceMotion ? subroutine.inEffect : .loop)
            .transition(.opacity)
        }
    }

    /// A workout's `row` with its tap, VoiceOver's moves through `movable`, the order's workouts
    /// (none while Shuffle is on), and its gray Remove, outermost, as the workout screen's swipe
    /// is, so the stack's hold goes outside it. The tap sits inside the swipe and the hold, as an
    /// exercise row's does: the hold's UIKit press, once it begins, cancels the tap, and a swipe
    /// is a drag, which a tap never takes.
    private func actions(
        on row: RoutineRow,
        of id: Workout.ID,
        at place: Int,
        in movable: [Workout],
    ) -> some View {
        row
            .onTapGesture {
                Task {
                    await session.open(
                        id,
                        weightUnit: weightUnit,
                        from: .routine,
                        in: subroutine.id,
                    )
                }
            }
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("routine.row")
            // None where it would do nothing: at an end, to a subroutine that has it, or, as a
            // hold does nothing then, while Shuffle is on.
            .accessibilityActions {
                if !movable.isEmpty {
                    if place > 0 {
                        Button("Move up") { step(movable, at: place, wentUp: true) }
                    }
                    if place + 1 < movable.count {
                        Button("Move down") { step(movable, at: place, wentUp: false) }
                    }
                    let routine = session.routine
                    let others = routine.destinations(for: id, from: subroutine.id)
                    ForEach(others, id: \.self) { other in
                        Button("Move to \(routine.spokenName(of: other, among: others))") {
                            move(id, other)
                        }
                    }
                }
            }
            // The system draws a swiped action `WorkoutsScreen.swipeInset` from the end of the
            // view it swipes: that view reaches past the row's content into the card's inset,
            // so Remove sits as far from the content as the content sits from the card's edge
            // at rest, and ends in line with the row's line, as Workouts' Delete does. The row
            // is laid out, and held, at its content's width.
            .padding(.trailing, Self.swipeRoom)
            .rowSwipe("Remove", value: id, tint: .pp(.rail)) { id in
                withAnimation(.snappy) { session.removeFromRoutine(id, in: subroutine.id) }
            }
            .padding(.trailing, -Self.swipeRoom)
    }

    /// How far a row's swipe reaches past its content into the card's inset.
    private static let swipeRoom = Spacing.md - WorkoutsScreen.swipeInset
}

/// A workout's row as its card shows it, and as the page does while it is held.
struct RoutineRow: View {
    let workout: Workout
    let name: String
    /// Its number in an order a hold moves it in, nil where none does.
    let place: Int?
    let next: WorkoutNext
    @Environment(\.locale) private var locale

    var body: some View {
        let line = next.routineLine(of: workout.id)
        SubroutineRow(
            name,
            place: place,
            length: workout.length,
            spokenLength: workout.estimate?.spokenLength(locale: locale),
            next: line?.next,
            spokenNext: line?.spoken,
        )
    }
}

extension RoutineCard {
    private func reorder(_ ids: [Workout.ID]) {
        session.reorderRoutine(ids, in: subroutine.id)
    }

    /// Moves the workout at `place` in `movable`, the order's workouts, one place with
    /// VoiceOver's Move up or Move down, and says which workout it passed, by the name its row
    /// shows, as the workout screen's rows do. Offered only where that place is in the order.
    private func step(_ movable: [Workout], at place: Int, wentUp: Bool) {
        let to = wentUp ? place - 1 : place + 1
        let passed = namer.listedName(of: movable[to])
        var ids = movable.map(\.id)
        ids.insert(ids.remove(at: place), at: to)
        reorder(ids)
        AccessibilityNotification.Announcement(movedPast(passed, wentUp: wentUp)).post()
    }

    /// Turns Shuffle on or off in two moves (`OrderTurn`): on, the grips go first, then the rows
    /// move; off, the rows move first, then the grips come back. The rows go straight to their new
    /// places in one move on `.rearrange`, each that moves rising onto a held card's shadow as it
    /// leaves and settling as it arrives (`ReorderStack`'s `isRearranging`), as plain blocks: the
    /// lines under them fade where they are as the move starts and back once the rows land, and a
    /// day line's old word rolls to its new one as the move starts (`rollsWords(on:)`). No haptic,
    /// as with any menu's row. With Reduce Motion, all at once: nothing rises, and the new order
    /// crossfades in on `.fade`.
    private func choose(_ ordering: Subroutine.Ordering) {
        shuffleTurn.play(
            to: ordering,
            gripsGoFirst: ordering == .shuffle,
            reduceMotion: reduceMotion,
            choose: take,
        )
    }

    /// Stores the `ordering` chosen, as its turn makes the change, or ends unplayed.
    private func take(_ ordering: Subroutine.Ordering) {
        session.chooseOrdering(ordering, in: subroutine.id)
    }
}
