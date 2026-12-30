import DesignSystem
import SwiftUI
import WorkoutStore

/// The rest between two exercises, after the last set of one, when the workout stores a rest
/// after it. While the exercise is current, its caption line's end says the rest that will follow
/// the set, "next rest 1:00" (`afterText(for:)`). The rest is a stop on the way: logging the last
/// set plays a move to the next exercise with the rest as its destination (`RailStop.rest(in:)`),
/// with a move's pulse (`SetMotion`): from the tap the row closes to a done row and the rest opens
/// under it (`RestBlock`), the list staying where it is, as the next exercise grows a step
/// (`isNextUp`), all still by the time the pulse, shooting down, reaches the
/// word "Rest", where it plops and wiggles (`SetMotion.aroundRest(_:)`), short of the next
/// exercise's node. Through the rest the dot waits there, the current node's size and steady
/// green, with nothing on the rail to mark the place (`restDotRow`). As the countdown reaches 0
/// it holds 0:00 a second (`LiveWorkout.restHold`), then the same move plays from the rest to
/// the next exercise's node, the rest closing and the exercise opening at once, on its own
/// "Start in" (decided 2026-11-24).
///
/// In a superset only a round's last member rests. With a round left, the rest opens above the
/// first member (`restRow(of:in:)`): the pulse runs up the loop and on up the rail to the word,
/// the list scrolling it under the bar, the row left closing, and the rest opening, all from the
/// tap, and at 0 the dot moves down to the first member; its count stands as far above that
/// member's name as a rest between exercises stands above the next one's (`LabelWithRest`).
/// After the last round it opens under the last member.
///
/// Through any rest the key at the bottom swaps, as keys swap, for Skip rest, wide, gray, filling
/// with the done purple from its leading edge as the rest runs (`restKeyFill`), full at 0:00,
/// and +15 s beside it (`CountKeys`), the + above it staying put. There is no bar under the
/// countdown. Skip rest ends the rest at the tap (`skipRest()`): its keys go, the + riding down
/// with them to sit low, and its count holds the time it had left a quarter second
/// (`LiveWorkout.skipHold`), then as it goes, never 0:00 (`LiveWorkoutRest.shownLeft(atClock:)`),
/// and the screen moves on as at a rest's end; +15 s steps the fill back and turns the
/// countdown, the dot staying put. A pause holds the countdown, white, and swaps the keys for
/// Continue (`LiveWorkoutKey.continueWorkout`), the fill held, purple, as they go. Taps on them
/// while the rest is still coming in, as a double tap's second on Log set, through 0:00's hold,
/// or after a skip, do nothing. With Reduce Motion, each move is one crossfade, the dot at the
/// word through the rest.
///
/// Between two sets of one plain exercise, the rest takes the figures' slot (`SlotCount`); done one
/// side at a time, after a set's second side, never between its sides. From the tap, everything
/// the log changes moves on one curve (`SetMotion.restSwap`), and the exercise's node stays
/// steady green; with Reduce Motion it crossfades in and out.
///
/// A rest runs on the workout's clock from its log, its taps kept with the set logged
/// (`LiveWorkout.extendingRest(by:at:)`, `skippingRest(at:)`), so a pause stops it, and a
/// relaunch or a return from the background opens in it, drawn and settled, at the time left, or
/// past its end on the next set (`LiveWorkoutPhase(resuming:at:)`).
/// VoiceOver hears "Rest" and its length at the log, "Rest, 1 minute", and the set up at its end
/// (`announce(_:due:)`); its focus stays on the key, which swaps for Skip rest and +15 s. It reads
/// the countdown as its own element, with the time left, and the keys as "Skip rest", its value
/// the time left, and "Plus 15 seconds". At its end the phone taps once, heavy (`restEnds`).
extension WorkoutScreen {
    /// Whether the screen rests between exercises.
    var isResting: Bool {
        phase.resting != nil
    }

    /// The rest running after the last set, as stored, while the screen rests.
    var resting: LiveWorkoutRest? {
        isResting ? live?.rest() : nil
    }

    /// The rest as drawn, with the workout it runs on: the one running, or the one End came in
    /// until the list leaves it (`LiveWorkoutPhase.drawnRest`). None while its set is not yet
    /// drawn, as at its log: the rest found then was the one before, and Skip rest filled from
    /// it.
    var drawnResting: (rest: LiveWorkoutRest, workoutSession: WorkoutSession)? {
        guard let drawn = phase.drawnRest, let shown,
              let rest = shown.rest(after: drawn.set)
        else { return nil }
        return (rest, shown.workoutSession)
    }

    /// The rest's opening, from the log: the dot leaves now, and as it does the row closes and
    /// the rest opens, on a close's curve. Between two sets of one exercise, from the tap, the
    /// rest and the figures swap in their slot as the segment turns and the line rolls on.
    func startRest() {
        // From a mark, the rest it leads to, which `show()` enters.
        let resting = phase.leadsTo.resting
        if resting?.isWithinExercise == true {
            return startRestBetweenSets()
        }
        guard let rest = resting, let live,
              let row = restRow(of: rest, in: live.workoutSession)
        else { return }
        // Back up a superset's loop, the round's rest opens above its first member, maybe out of
        // sight: the list scrolls it under the bar from the tap, on the dot's way there. Its pitch
        // at rest is measured with no rest around it (`restingContent(_:in:)`): measured at the
        // rest's end, it held the rest, and the next move overshot.
        let way = SetMotion.Way(isBack: rest.isBack)
        let target = rest.isBack ? landing(on: row, leaving: rest.set.row) : nil
        withTransaction(\.disablesAnimations, true) {
            makeRoomBelow()
            if let target {
                liftScroll(to: target)
            }
        }
        guard !reduceMotion else {
            // One crossfade into the rest, the dot at its word.
            beginCrossfade(scrollingTo: target ?? scrollBeat.scrolledY)
            return sequence.run {
                try await crossfade {
                    phase.show()
                    phase.landRest()
                    landings += 1
                }
                phase.settleRest()
                endRest()
            }
        }
        // A move to the next exercise with the rest as its destination: the same pulse, the row
        // left closing and the rest opening from the tap, still by the time the pulse gets there.
        // A round's rest above opens with the scroll: on the shift's curve, it came in all at
        // once, a beat after the scroll stopped.
        withAnimation(SetMotion.aroundRest(way)) {
            phase.show()
            growthLift = 0
        }
        railPulse = RailPulse(
            from: .node(rest.set.row),
            to: .rest(in: row),
            way: way,
            run: (railPulse?.run ?? 0) + 1,
        )
        sequence.run {
            let start = ContinuousClock.now
            try await beat(until: start + .seconds(SetMotion.landing(way)))
            landings += 1
            // At once, under the plop: the dot waiting at the rest is the plop's size and green.
            withTransaction(\.disablesAnimations, true) {
                _ = phase.landRest()
            }
            try await beat(until: start + .seconds(SetMotion.move(way)))
            phase.settleRest()
            // A rest ended while the move into it played goes on now.
            endRest()
        }
    }

    /// Between two sets of one exercise, from the tap, the rest and the figures swap in their
    /// slot. With Reduce Motion, the list's crossfade, as every move has: set at once, the rest
    /// cut in on one frame.
    private func startRestBetweenSets() {
        guard !reduceMotion else {
            beginCrossfade(scrollingTo: scrollBeat.scrolledY)
            return sequence.run {
                try await crossfade { phase.show() }
                phase.settleRest()
                // A rest ended while it faded in goes on now.
                endRest()
            }
        }
        withAnimation(SetMotion.restSwap) { _ = phase.show() }
        sequence.run {
            try await beat(until: ContinuousClock.now + .seconds(SetMotion.roll))
            phase.settleRest()
        }
    }

    /// The row whose rest the dot waits at: from the pulse's landing there until the next one
    /// sets off from it.
    var restDotRow: WorkoutExercise.ID? {
        guard let rest = phase.drawnRest, !rest.isWithinExercise, rest.beat >= .landed,
              let shown
        else { return nil }
        return restRow(of: rest, in: shown.workoutSession)
    }

    /// Whether an exercise is in the finger (`RowHold`).
    var isRowHeld: Bool {
        rowHold.isHeld
    }

    /// An exercise held or let go: let go, the screen settles on what the Watch moved on to
    /// meanwhile.
    func noteHold(_ isHeld: Bool) {
        let wasCut = rowHold.isCut && !isHeld
        rowHold = RowHold(isHeld: isHeld, isCut: rowHold.isCut && isHeld)
        if wasCut {
            settleAtOnce()
        }
    }

    /// The rest is over: the move to the next exercise plays as one with no rest from its log,
    /// its pulse setting off from the dot. Not while an exercise is in the finger: the rest's
    /// watch ends it once it is let go, however the hold ends.
    func endRest() {
        guard !isRowHeld, let rest = phase.resting, let workoutSession = session.workoutSession,
              let next = live?.currentSet,
              resting.map({ workoutSession.clock(at: .now) >= $0.leaveClock }) ?? true
        else { return }
        // A timed set next counts from the rest's end, in the same update as the rest ends.
        session.beginCount()
        if rest.isWithinExercise {
            // The next set's figures swap back into their slot as the line rolls on, and Log set
            // comes back in place with them, taking a log once they are up.
            guard rest.beat < .returning, !isCrossfading else { return }
            restEnds += 1
            announce(.restEnded, due: resting?.leaveClock)
            guard !reduceMotion else {
                beginCrossfade(scrollingTo: scrollBeat.scrolledY)
                return sequence.run {
                    try await crossfade { phase.endRest() }
                    phase.settleReturn(in: arrive())
                }
            }
            withAnimation(SetMotion.restSwap) { _ = phase.endRest() }
            return sequence.run {
                try await beat(until: ContinuousClock.now + .seconds(SetMotion.roll))
                withTransaction(\.disablesAnimations, true) {
                    _ = phase.settleReturn(in: arrive())
                }
            }
        }
        // Not again while its fade waits for its turn to start.
        guard rest.beat == .settled, !isCrossfading else { return }
        restEnds += 1
        announce(.restEnded, due: resting?.leaveClock)
        // From the rest's height, not the row's pitch at rest, which a relaunch into the rest never
        // measured (the list landed in a second motion). Before a superset's next round the rest
        // closes above
        // the next row, in its own row, whose top stays where it is: a short move down.
        let target = rest.isBack
            ? landing(on: next.row, leaving: rest.set.row)
            : landing(on: next.row, closingRestUnder: rest.set.row)
        guard !reduceMotion else {
            return crossfadeOn(to: next, scrollingTo: target, endingRest: true)
        }
        if let target {
            withTransaction(\.disablesAnimations, true) { liftScroll(to: target) }
        }
        // The next exercise opens as the dot leaves the word; the list scrolls it under the bar
        // once the dot has landed: from the tap, the dot rose under the bar and came back down.
        withAnimation(SetMotion.aroundRest(.down)) { _ = phase.endRest() }
        withAnimation(SetMotion.moving(.down)) { growthLift = 0 }
        railPulse = RailPulse(
            from: .rest(in: restRow(of: rest, in: workoutSession) ?? rest.set.row),
            to: .node(next.row),
            way: .down,
            run: (railPulse?.run ?? 0) + 1,
        )
        land(.down, scrollingTo: target)
    }

    /// Puts room under the list's end, out of sight (`isMakingRoom`). A position bound to an edge,
    /// as an add's scroll to the list's end leaves it, is held where the list is first: left on
    /// the edge, it followed the end down into the room, off the screen, the rows gone for a
    /// rest's length. Only then, so a list still coasting from a flick carries on. A row still
    /// entering stays where it is. In a transaction with animations off.
    func makeRoomBelow() {
        if scrollPosition.edge != nil {
            scrollPosition.scrollTo(y: scrollBeat.scrolledY)
        }
        isMakingRoom = true
        endFollow = nil
    }

    /// Scrolls to `target` at once, the list drawn lifted back to where it was, for the move's
    /// own animation to run the lift to 0 (`GrowthLift`). In a transaction with animations off.
    func liftScroll(to target: CGFloat) {
        growthLift = target - scrollBeat.scrolledY
        scrollPosition.scrollTo(y: target)
    }

    /// The row a rest between exercises is drawn in, `workoutSession` holding the set it follows:
    /// the row left, under its label; before a superset's next round, the first member's, above it.
    func restRow(of rest: LiveWorkoutPhase.Resting, in workoutSession: WorkoutSession)
        -> WorkoutExercise.ID?
    {
        restRow(after: rest.set, isBack: rest.isBack, in: workoutSession)
    }

    /// The same, for the rest after `set`, as a move out of one names it.
    func restRow(after set: PlannedSet, isBack: Bool, in workoutSession: WorkoutSession)
        -> WorkoutExercise.ID?
    {
        isBack
            ? LiveWorkout(workout: workout, workoutSession: workoutSession).currentSet?.row
            : set.row
    }

    /// What follows `set` at its caption line's end, before it is logged
    /// (`LiveWorkout.follower(of:after:)`): "next rest 1:00" where a rest will run after it,
    /// never for a rest of 0 s, which runs none; "last set" on the workout's last; else nothing.
    /// `earlier`, sets taken as logged first.
    func afterText(
        for set: PlannedSet,
        in shown: LiveWorkout,
        after earlier: [PlannedSet] = [],
    ) -> CaptionEnd? {
        switch shown.follower(of: set, after: earlier) {
        case .lastSet:
            let last = String(localized: "last set")
            return CaptionEnd(text: .init(last), spoken: last)
        case let .rest(seconds):
            return thenRest(seconds)
        case nil:
            return nil
        }
    }

    /// "next rest 1:00", for a rest of `seconds`, and in words, "next rest 1 minute".
    func thenRest(_ seconds: Int) -> CaptionEnd {
        let clock = RestBlock.text(Double(seconds), locale: locale)
        let words = RestBlock.spoken(Double(seconds), locale: locale)
        return CaptionEnd(
            text: .init(label: String(localized: "next"), String(localized: "rest \(clock)")),
            spoken: String(localized: "next rest \(words)"),
        )
    }

    /// What the rest's watch waits on: +15 s, a skip, a pause, or a resume starts it again, as
    /// does an exercise let go from the finger, which a rest's end waited for.
    var restWatch: RestWatch? {
        guard let resting, let workoutSession = session.workoutSession else { return nil }
        return RestWatch(
            endClock: resting.endClock,
            leaveClock: resting.leaveClock,
            isPaused: workoutSession.isPaused,
            isRowHeld: isRowHeld,
        )
    }

    /// Sleeps to where the screen moves on (`LiveWorkoutRest.leaveClock`), once 0:00 has held
    /// a second, or a skip's time a quarter second, then ends the rest; never while paused. Before
    /// another exercise it wakes at 0:00 too, to note the hold (`isRestUp`). A rest
    /// gone while the screen rests, its row's rest set to 0 or the row deleted, ends at once. The
    /// rest's end is
    /// on the workout's clock, which runs on the wall clock, and the sleep on the device's: woken
    /// with time left, as after the wall clock stepped back, it sleeps on to the end.
    func watchRest() async {
        isRestUp = false
        guard isResting else { return }
        while let resting {
            guard let workoutSession = session.workoutSession,
                  !workoutSession.isPaused else { return }
            let clock = workoutSession.clock(at: .now)
            var left = resting.leaveClock - clock
            guard left > 0 else { break }
            if resting.leadsToAnotherExercise {
                isRestUp = resting.skippedAt != nil || clock >= resting.endClock
                if !isRestUp {
                    left = min(left, resting.endClock - clock)
                }
            }
            guard await (try? Task.sleep(for: .seconds(left), tolerance: .zero)) != nil
            else { return }
        }
        endRest()
    }
}

struct RestWatch: Equatable {
    let endClock: Double
    let leaveClock: Double
    let isPaused: Bool
    let isRowHeld: Bool
}

/// An exercise in the finger, lifted or held by its node (`RailHolding`): a rest's end waits
/// until it is let go, as does the Watch's moving the screen on (`isCut`), so the list never
/// moves on from a rest under the finger (decided 2026-12-23). A timed set running out still
/// logs.
struct RowHold: Equatable {
    var isHeld = false
    /// The Watch moved the workout on while it was held: the screen settles at the release.
    var isCut = false
}
