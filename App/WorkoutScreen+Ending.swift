import DesignSystem
import SwiftUI

/// The workout's finishes, each popping a "+" off the key on each of two beats: the first with
/// a medium impact, the second, `PrimaryKeyButtonStyle.finishBeat` later, with a heavy one
/// (`finishHaptics(_:)`).
struct FinishBeats {
    private(set) var first = 0
    /// When the first beat played, which the second counts from.
    private(set) var struck: ContinuousClock.Instant?

    /// The first beat, now.
    mutating func strike() {
        first += 1
        struck = .now
    }
}

extension WorkoutScreen {
    /// Finishes the workout, from the key with no dialog, or from End's Finish: two "+"s pop
    /// off the key a beat apart, each with an impact, and meet as "++" over a still screen
    /// (`end(holdingStill:_:)`); once they have gone the screen turns into the finished workout
    /// (`FinishedView`), whose Done goes on to Log (`leaveFinished()`). An exercise still current
    /// closes first, as the "++" fades, and the screen turns as it has closed. Until then no touch
    /// reaches the app (`windowTouchesOff(_:)`,
    /// `AppSession.isHeldStill`). With VoiceOver, straight to it, with no burst, the two impacts
    /// still playing a beat apart.
    /// From the dialog, the workout ends as of End's tap (`EndAsk`).
    func finish() {
        finish(at: session.finishDate())
    }

    /// The same, the workout finished at `date`: the Watch's Finish, at the wrist's tap, which
    /// can reach the phone late when it was out of reach.
    func finish(at date: Date) {
        guard !voiceOver else {
            guard end(holdingStill: true, { session.finish(at: date) }) else { return }
            finishBeats.strike()
            session.showFinished()
            return
        }
        let hold = PrimaryKeyButtonStyle.finishBurst + PrimaryKeyButtonStyle.finishRest
        guard end(holdingStill: true, { session.finish(at: date) }) else { return }
        // The burst draws its second "+" on the same constant as the second impact, from the
        // first's trigger.
        finishBeats.strike()
        let start = ContinuousClock.now
        guard !reduceMotion, currentID != nil || phase.drawnRest != nil else {
            doneReads = start + .seconds(hold + Motion.fade)
            session.showFinished(after: .seconds(hold))
            return
        }
        let closes = PrimaryKeyButtonStyle.finishFade
        let shows = closes + Self.endBeat
        doneReads = start + .seconds(shows + Motion.fade)
        session.showFinished(after: .seconds(shows))
        sequence.run {
            try await beat(until: start + .seconds(closes))
            withAnimation(Self.endCurve) {
                _ = phase.listSettles()
                resizes += 1
            }
        }
    }

    /// Whether the screen shows the workout just finished, until Done.
    var isFinished: Bool {
        session.screen == .finished
    }

    /// Whether the workout's rows turn into the finished one's where they are; otherwise, with
    /// Reduce Motion too, one screen fades to the other, with Reduce Motion once the first is gone.
    var turnsInPlace: Bool {
        !reduceMotion && session.finished?.keepsRows(in: session.exercises) == true
    }

    /// Done goes to Log through the drawer, where the workout comes in; it and the next day, which
    /// turns it back into the workout, are the ways off a finished workout: the drawer keeps shut
    /// (`AppSession.isDrawerLocked`), so ++ isn't there.
    /// With VoiceOver it goes straight there. A tap before it has faded in, where the time was,
    /// is the time's, late, and does nothing.
    func leaveFinished() {
        if let doneReads, doneReads > .now { return }
        guard !voiceOver else {
            session.showLog()
            return
        }
        session.showThroughDrawer(.log, reduceMotion: reduceMotion)
    }
}

/// Where the list's first row is, from the bar down, read as the workout finishes and never in
/// `body`, so a scroll draws nothing again.
final class FirstRow {
    var top: CGFloat?
    /// The lines under the title at rest and with the sets done among them.
    var headAtRest: CGFloat = 0
    var headWithSets: CGFloat = 0

    /// How far the sets' line moves the rows down as it opens.
    var setsRoom: CGFloat {
        headWithSets - headAtRest
    }
}

/// The workout's list as it goes: at once its rows, which the finished workout's stand in for, and
/// in a quick fade what is above them, its title and equipment.
struct HeadLeaves: Transition {
    let firstRow: FirstRow

    func body(content: Content, phase: TransitionPhase) -> some View {
        content
            .clipShape(Above(line: phase.isIdentity ? nil : firstRow.top))
            .opacity(phase.isIdentity ? 1 : 0)
    }

    /// Everything above `line`, or everything.
    private nonisolated struct Above: Shape {
        let line: CGFloat?

        func path(in rect: CGRect) -> Path {
            let everything = rect.insetBy(dx: 0, dy: -1000)
            guard let line else { return Path(everything) }
            return Path(everything.intersection(
                CGRect(x: rect.minX, y: -1000, width: rect.width, height: 1000 + line),
            ))
        }
    }
}

extension View {
    /// End's dialog on `screen`, and the wait to ask in it about a workout left open.
    func finishing(_ screen: WorkoutScreen) -> some View {
        endWorkoutDialog(choosing: screen.$ownEnd, session: screen.session)
            .task(id: screen.leftOpenWatch) { await screen.watchLeftOpen() }
    }

    /// A finish's two impacts, the second `PrimaryKeyButtonStyle.finishBeat` after the first.
    /// Played above the screens, which a finish with VoiceOver takes away at once, so the second
    /// impact's wait outlives them.
    func finishHaptics(_ beats: Binding<FinishBeats>) -> some View {
        modifier(FinishHaptics(beats: beats))
    }
}

private struct FinishHaptics: ViewModifier {
    @Binding var beats: FinishBeats
    @State private var second = 0

    func body(content: Content) -> some View {
        content
            .sensoryFeedback(.made, trigger: beats.first)
            .sensoryFeedback(.ended, trigger: second)
            .task(id: beats.first) {
                guard let struck = beats.struck else { return }
                let due = struck + .seconds(PrimaryKeyButtonStyle.finishBeat)
                guard await (try? beat(until: due)) != nil else { return }
                second += 1
            }
    }
}

/// End's motion, once `end(holdingStill:_:)` has set the phase to its ending.
extension WorkoutScreen {
    /// End's motion from the key leaving, with `change` on the curve the bar moves on.
    func playEnding(tookOver: Bool, _ change: () -> Void) {
        // The workout's key slides down as it fades, and Start stays away until the list has
        // landed: taken out with no animation, the key went on the frame.
        withAnimation(.fade) {
            _ = phase.keyLeaves()
        }
        guard !reduceMotion else {
            withAnimation(Self.crossfadeCurve) { change() }
            beginCrossfade(scrollingTo: 0)
            return sequence.run {
                let start = ContinuousClock.now
                try await laterTurn()
                try await crossfade {
                    phase.listLeaves()
                    // Any room Start or a move was keeping: there is no landing after End.
                    isMakingRoom = false
                    closingRoomTop = nil
                } meanwhile: {
                    try await beat(until: start + .seconds(Motion.fade))
                    fadeTime()
                }
                keyReturns { phase.rest() }
            }
        }
        if tookOver {
            withAnimation(Self.endCurve) { change() }
        } else {
            shrink(storing: change)
        }
        sequence.run {
            let start = ContinuousClock.now
            if tookOver {
                try await laterTurn()
                shrink()
            }
            // Once the time has faded out of its key, the key's glass goes, the bar fading it:
            // taken out with no animation, it went on the frame. A beat in the sequence by design.
            try await beat(until: start + .seconds(Motion.fade))
            fadeTime()
            // Start comes back as the list lands, a beat in the sequence by design: the
            // animation's completion came a few frames after the rows had stopped.
            try await beat(until: start + .seconds(Self.endBeat))
            if startDrop != 0 {
                // Ended as Start rode down: it comes back from out of sight.
                withTransaction(\.disablesAnimations, true) { startDrop = 0 }
                try await laterTurn()
            }
            keyReturns { phase.rest() }
        }
    }

    /// End's one motion, with `change` when End took over nothing: the list leaving the workout,
    /// the current exercise shrinking, the rows
    /// below closing up, and the list scrolling to its top, on the rows' own animation: until it
    /// has ended, room under the list's end holds, so the shrinking content doesn't pull the
    /// scroll up, and a loop's heads ease to their new places, as at Start (`listResizes(_:)`).
    private func shrink(storing change: () -> Void = { }) {
        withAnimation(Self.endCurve) {
            change()
            phase.listLeaves()
            scrollPosition.scrollTo(edge: .top)
            resizes += 1
            // Any room a move to the next exercise or the last set's close left: the resize
            // holds the room from here.
            isMakingRoom = false
            closingRoomTop = nil
            growthLift = 0
        }
    }

    /// The time fades out of its key as the workout ends, and then the key's glass goes.
    private func fadeTime() {
        withAnimation(.fade) { _ = phase.timeFades() }
    }
}
