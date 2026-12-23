import DesignSystem
import SwiftUI
import UIKit
import WorkoutStore

/// What VoiceOver hears in a workout as something becomes yours to do, one short line, and
/// nothing for what you just did yourself (decided 2026-12-23), each posted where its change is
/// written, beside its haptic (`LiveWorkout.cue(for:at:)`):
///
/// - Start landing on the first set, or a rest ending, by itself or after Skip rest: the set's
///   row label, "Dumbbell row, Set 2 of 3, Left, 10 reps, 25 pounds".
/// - "Start in" running out: "Go".
/// - A log into a rest: "Rest, 1 minute". After the last set: "Finish workout". On to another
///   exercise, a set's other side, or a superset's next member: that set's label. The same
///   exercise's next set, which the key still logs: nothing.
/// - A timed set's count running out: "Logged", then what follows, in one line.
///
/// Away from the front, locked or in the background, nothing is said; back, only what is up now,
/// once (`CueGate`). With VoiceOver off, nothing is worked out.
extension WorkoutScreen {
    /// Tells VoiceOver what `moment` leaves up, the workout as stored just after it. `due`, the
    /// workout's clock a moment that comes by itself was due at: one noticed after time away
    /// says what is up now instead (`LiveWorkout.isLate(due:at:)`).
    func announce(_ moment: WorkoutMoment, due: @autoclosure () -> Double? = nil) {
        guard UIAccessibility.isVoiceOverRunning, let live else { return }
        let now = Date.now
        let cue = cues.gate.pass(
            live.cue(for: moment, at: now),
            isActive: UIApplication.shared.applicationState == .active,
            isLate: due().map { live.isLate(due: $0, at: now) } ?? false,
        ) { live.upNow(at: now) }
        post(cue, in: live)
    }

    /// Back at the front: what is up now, where a moment passed while the app was away.
    func announceReturn() {
        guard UIAccessibility.isVoiceOverRunning, let live else { return }
        let now = Date.now
        post(cues.gate.comesBack { live.upNow(at: now) }, in: live)
    }

    private func post(_ cue: WorkoutCue?, in live: LiveWorkout) {
        guard let cue else { return }
        let line = cue.text(
            label: { spokenUpNext($0, in: live) },
            time: { RestBlock.spoken(Double($0), locale: locale) },
        )
        AccessibilityNotification.Announcement(line).post()
    }

    /// `set` as its row's label reads it, at its own numbers in `live`.
    private func spokenUpNext(_ set: PlannedSet, in live: LiveWorkout) -> String {
        guard let item = workout.exercises.first(where: { $0.id == set.row }) else { return "" }
        return item.at(live.numbers(of: set))
            .focus(on: set, inSuperset: workout.isInSuperset(item.id), locale: locale)
            .spokenUpNext(title: item.exercise.name)
    }
}

/// The lines said so far, held by the screen and not observed: nothing drawn reads them.
final class SpokenCues {
    var gate = CueGate()
}

extension View {
    /// Says what is up now as the app comes back to the front, on `screen`.
    func announcesReturn(_ screen: WorkoutScreen) -> some View {
        onReceive(
            NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification),
        ) { _ in screen.announceReturn() }
    }
}
