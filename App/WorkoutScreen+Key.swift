import DesignSystem
import SwiftUI
import WorkoutStore

/// The screen's one key, at the bottom: Start, then in a workout what logs its sets, goes back
/// to the current exercise while it is scrolled away, and finishes the workout; while the
/// workout is paused, Continue, which resumes it (VoiceOver: "Continue workout"), and End to its
/// left, there only then (`PausedKeys`).
extension WorkoutScreen {
    /// The key as the workout stands: what it says, which the bar swaps as its kind changes
    /// (`primaryKeyBar`), and what a tap does.
    var liveKey: LiveWorkoutKey {
        LiveWorkoutKey(
            stored: live,
            shown: shown,
            phase: phase,
            wayBack: keyWayBack,
            isScrolledAway: currentPlace?.isScrolledAway == true,
        )
    }

    /// The key that `primaryKeyBar` holds, for `role`. Within a kind, one key whose words
    /// change; across kinds, another key, which the bar swaps in. While the bar has it out in a
    /// swap, a tap or a VoiceOver activation does nothing, and the key stays enabled, so
    /// VoiceOver doesn't read it dimmed for the swap's length. During a rest the bar swaps it for
    /// Skip rest, filling as the rest runs, and +15 s (`CountKeys`), and back as the rest ends;
    /// paused, for End and Continue, or End and Finish workout.
    @ViewBuilder
    func key(_ role: LiveWorkoutKey.Role, isOut: Bool) -> some View {
        if role == .rest {
            CountKeys(
                text: spokenKey(role),
                filling: restKeyFill,
                spoken: .left,
                isOut: isOut,
                onKey: { press(liveKey.skipRest) },
                onExtend: { press(liveKey.extendRest(by: 15)) },
            )
        } else if case let .count(text) = role {
            countKeys(text, isOut: isOut)
        } else if role.showsEnd {
            PausedKeys(
                // The word alone, in Log set's light key (decided 2026-11-24).
                text: role == .continueWorkout ? String(localized: "Continue") : spokenKey(role),
                spoken: spokenKey(role),
                isOut: isOut,
                onEnd: { press(liveKey.end) },
                onKey: { tapKey() },
            )
        } else if role == .start {
            startKey(isOut: isOut)
        } else {
            mainKey(role, isOut: isOut)
        }
    }

    /// Start, or for a workout the routine has on a later day, "Start early", with how long until
    /// then in a tab on the key's top, "In 2 days" (`WorkoutNext.early(for:locale:)`). It starts
    /// the same.
    private func startKey(isOut: Bool) -> some View {
        let early = WorkoutNext(session, openedFrom: session.openedFrom, calendar: .current)
            .early(for: workout.id, locale: locale)
        let words = early == nil
            ? String(localized: "Start") : String(localized: "Start early")
        return Button {
            if !isOut {
                tapKey()
            }
        } label: { Label(words, systemImage: "play.fill") }
            .accessibilityLabel(
                early.map { String(localized: "Start early. Scheduled \($0.spoken).") } ?? words,
            )
            .keyTab(early?.words)
    }

    private func mainKey(_ role: LiveWorkoutKey.Role, isOut: Bool) -> some View {
        Button {
            if !isOut {
                tapKey()
            }
        } label: { keyLabel(role) }
            .accessibilityLabel(spokenKey(role))
            // Not on Start (`startKey`), which the tests find by its label.
            .accessibilityIdentifier("liveWorkout.key")
    }

    @ViewBuilder
    private func keyLabel(_ role: LiveWorkoutKey.Role) -> some View {
        switch role {
        case let .back(exercise, isAbove):
            // Whole, wrapping at the largest text sizes rather than cut short.
            Label(exercise, systemImage: isAbove ? "arrow.up" : "arrow.down")
        case .start, .log, .finish, .finishPaused, .rest, .count, .continueWorkout:
            // One branch, so words that stay are the same view: a branch per role crossfaded
            // "Log last set" into itself as the last set's row closed, which dimmed it.
            Text(verbatim: spokenKey(role))
        }
    }

    private func spokenKey(_ role: LiveWorkoutKey.Role) -> String {
        switch role {
        case .start: String(localized: "Start")
        case let .log(text), let .count(text): text
        case let .back(exercise, _): String(localized: "Go to current exercise, \(exercise)")
        case .finish, .finishPaused: String(localized: "Finish workout")
        case .rest: String(localized: "Skip rest")
        case .continueWorkout: String(localized: "Continue workout")
        }
    }

    /// A tap on the key, as `LiveWorkoutKey.tap` says. Nothing while a row's sheet is up: it covers
    /// the key, but a tap as it began to rise, as after Create, reached the key and started or
    /// logged behind it. While the key swaps, `key` drops the tap.
    func tapKey() {
        guard editing == nil else { return }
        press(liveKey.tap)
    }

    /// What a tap on a key does, by finger or VoiceOver.
    func press(_ tap: LiveWorkoutKey.Tap) {
        closeHeartRate()
        perform(tap)
    }

    /// +15 s on the rest running: the key's fill steps back at once and the countdown turns; the
    /// dot stays put. Only when `LiveWorkoutKey.extendRest(by:)` says so.
    private func extendRest(by seconds: Int) {
        withAnimation(SetMotion.restRoll) {
            session.extendRest(by: seconds)
        }
    }

    /// Skip rest: the tap is stored with the rest (`LiveWorkout.skippingRest(at:)`),
    /// its count holding the time it had left at the tap for `LiveWorkout.skipHold`
    /// (`LiveWorkoutRest.shownLeft(atClock:)`), then ending as one that ran out does, as the rest's
    /// watch says (`watchRest()`). Its keys go at the tap, on the swap a rest's end moves the key
    /// on (`SetMotion.restSwap`), the + going down with them: taken out with no animation, the +
    /// dropped on one frame. Only when `LiveWorkoutKey.skipRest` says so, and nothing where the
    /// rest takes no taps (`LiveWorkoutRest.takesTaps(atClock:)`), as the store skips nothing
    /// then.
    private func skipRest() {
        let now = Date.now
        guard let resting, let workoutSession = session.workoutSession,
              resting.takesTaps(atClock: workoutSession.clock(at: now))
        else { return }
        // Before `endRest()`'s animated swap: a new figure put in during the swap stood where it
        // ends from its first frame.
        restSkips += 1
        withAnimation(SetMotion.restSwap) {
            session.skipRest(at: now)
        }
    }

    /// Pauses or resumes the workout, from the time key at the top or from Continue.
    func togglePause() {
        movingKey { session.togglePause() }
    }

    /// A pause or a resume, `change`, with the key's motion for it. Where it
    /// brings the key in or takes it away (`LiveWorkoutKey.pauseMovesKey`), as in a set's "Start
    /// in", Continue comes up in and goes down out on the swap that brings the set's key in as
    /// "Start in" ends (`SetMotion.restSwap`), the + riding on it; with Reduce Motion, the bar
    /// fades it. Elsewhere the key changes kind, which the bar swaps on its own.
    func movingKey(_ change: () -> Void) {
        withAnimation(liveKey.pauseMovesKey ? SetMotion.restSwap : nil, change)
    }

    /// The fill of Skip rest: running while the rest runs, held where it stood while paused, in
    /// its own color, seen only as the keys swap out for Continue; held where it stood where End
    /// came mid-rest, or at a skip's tap, as the keys leave
    /// (`LiveWorkoutRest.shownLeft(atClock:)`);
    /// else full, as the keys leave once the rest is over. A skip with under `skipHold` left
    /// runs past its end in its hold while its count holds the time at the tap, so the fill
    /// reads what the count shows, not what is left.
    var restKeyFill: KeyFill {
        if let (_, workoutSession) = phase.restLeft,
           let left = LiveWorkout(workout: workout, workoutSession: workoutSession)
               .rest()
        {
            return KeyFill(
                length: Double(left.length),
                state: Self.countState(of: left, on: workoutSession, stopped: true),
            )
        }
        guard let rest = phase.drawnRest, rest.beat < .returning,
              let (resting, workoutSession) = drawnResting,
              resting.shownLeft(atClock: workoutSession.clock(at: .now)) > 0
        else { return .over }
        return KeyFill(
            length: Double(resting.length),
            state: Self.countState(of: resting, on: workoutSession, end: phase.drawnEnd),
        )
    }

    /// Shows End's dialog, or, left open, asks whether the workout is done. It is paused already,
    /// as End shows only then, so backing out leaves it paused, its keys still there.
    private func askToEnd() {
        guard editing == nil, !askIfDone() else { return }
        session.askToEnd()
        ask(.end)
    }

    /// What a tap on the key, or on End, Skip rest, or +15 s, does. A log is stored through the
    /// session at once and shown through `play(_:leadingTo:)`.
    func perform(_ tap: LiveWorkoutKey.Tap) {
        switch tap {
        case .start:
            pressStart()
        case .finish:
            if !askIfDone() {
                finish()
            }
        case .end:
            askToEnd()
        case .back:
            // With Reduce Motion the list jumps back, as the key's swap only fades.
            withAnimation(reduceMotion ? nil : .scroll, scrollToCurrent)
        case let .log(set, _, impact, step):
            log(set, impact: impact, leadingTo: step)
        case .skipRest:
            skipRest()
        case let .extendRest(seconds):
            extendRest(by: seconds)
        case let .extendCount(seconds):
            session.extendCount(by: seconds)
        case .continueWorkout:
            // As the time key at the top resumes it; only ever a resume.
            if session.workoutSession?.isPaused == true {
                togglePause()
            }
        case .nothing:
            break
        }
    }

    /// Only the current set: a key drawn before a jump, or a set taken back, still names the set of
    /// the exercise left.
    private func log(
        _ set: PlannedSet,
        impact: LiveWorkoutKey.Impact,
        leadingTo step: LiveWorkout.Step,
    ) {
        guard live?.currentSet == set else { return }
        if impact != .runOut, liveKey.countsAtRest {
            return logEarly(set, impact: impact, leadingTo: step)
        }
        switch impact {
        case .set: setLogs += 1
        case .side: sideLogs += 1
        case .runOut: countBeats.ends += 1
        }
        // Stored at once, at the numbers the row shows; then shown, from the workout before it.
        session.log(set)
        // A count run out is logged at its end, when it was due.
        let runsOut = impact == .runOut
        announce(
            .logged(set, byTime: runsOut),
            due: runsOut ? live?.workoutSession.sets.last?.clockWhenLogged : nil,
        )
        play(set, leadingTo: step)
    }

    /// Settles which way the key points: back to the current exercise while it is scrolled away,
    /// out of view, else none, which the bar swaps the key for. Called as the row crosses that
    /// line, as the scroll phase changes, and as a move lands. Held while a finger is on the list,
    /// so the key doesn't change under a thumb about to tap it; once the finger lifts, it follows
    /// the row as the list coasts, swapping as the row crosses the line rather than once the list
    /// stops (about 0.95 s after a flick, with the swap's 0.45 s after that, the key lagged the
    /// list). Not while moving on, whose row passes through the edge, nor before a relaunch has
    /// opened on the current exercise and the list has reported landing there. Nor while the
    /// list rubber-bands past its top: a flick back to the top pulled the current exercise mostly
    /// below the screen for a moment, and the key went from back up, to Log set, to back down, to
    /// Log set within 0.2 s. Past the end, the rows only go further the way they were going.
    func settleWayBack() {
        guard !isMovingOn, !opensOnCurrent, !scrollBeat.isJumping, !scrollBeat.isFingerOn,
              !scrollBeat.isPastTop
        else {
            return
        }
        let way: LiveWorkoutKey.WayBack? = if let place = currentPlace, place.isScrolledAway,
                                              currentID != nil
        {
            place.isAbove ? .up : .down
        } else {
            nil
        }
        guard way != keyWayBack else { return }
        keyWayBack = way
    }

    /// After a log that stays on the exercise, the beat the set is held for before the line
    /// rolls on, timed from the log. On the screen's sequence, so the screen going away stops it
    /// and shows the set at once (`stopSequence()`).
    func rollHeldSet() {
        sequence.run {
            let start = ContinuousClock.now
            try await beat(until: start + .seconds(SetMotion.heldRoll))
            withAnimation(SetMotion.rolling) {
                _ = phase.rollOn(in: arrive(lead: SetMotion.roll))
            }
        }
    }
}
