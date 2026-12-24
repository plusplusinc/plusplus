import Session
import SwiftUI
import WorkoutStore

/// A workout left open, two hours with nothing logged (`LeftOpen`): the screen asks whether it is
/// done, in End's dialog (`EndQuestion.leftOpen`), as the two hours pass with it on screen, or as
/// it next shows, after a relaunch too, and in place of what End or Finish workout does. Finish
/// ends it at its last logged set; with nothing logged, Discard keeps nothing. Keep going, or a
/// tap outside, runs it on as it was, not asked about again for another two hours. Until it is
/// answered nothing changes, and no count begins behind it (`LiveWorkout.beginningCount(at:)`).
/// It never covers a sheet: it waits for it to close.
extension WorkoutScreen {
    /// Asks whether the workout is done where it is left open; false where it isn't, and nothing
    /// is asked.
    func askIfDone() -> Bool {
        guard let open = session.leftOpen() else { return false }
        ask(.leftOpen(open))
        return true
    }

    /// Asks `question` in the dialog: this screen's own at the root, and for a workout pushed on
    /// the Workouts screen, that screen's, outside its navigation stack. Inside the stack, as this
    /// screen's own would be there, iOS showed a popover with an arrow.
    func ask(_ question: EndQuestion) {
        if let pushedEnd {
            pushedEnd.wrappedValue = EndChoices(
                question: question,
                finish: finish,
                discard: { _ = end(session.discard) },
                keepGoing: keepGoing,
            )
        } else {
            endQuestion = question
        }
    }

    /// The question showing, this screen's own or its pushed one's.
    private var asked: EndQuestion? {
        pushedEnd.map { $0.wrappedValue?.question } ?? endQuestion
    }

    /// What the wait for the two hours runs on: a set logged, a pause, a count, or an answer
    /// starts it again, as does a sheet or End's dialog going, which it waits for.
    var leftOpenWatch: LeftOpenWatch? {
        guard let workoutSession = session.workoutSession else { return nil }
        return LeftOpenWatch(
            session: workoutSession.id,
            sets: workoutSession.sets.count,
            count: workoutSession.count,
            pausedAt: workoutSession.pausedAt,
            keptGoingAt: workoutSession.keptGoingAt,
            canAsk: editing == nil && session.addExercise == nil && asked != .end,
        )
    }

    /// Asks once the workout is left open; takes the question back where it no longer is, as when
    /// the Watch's sets arrive under it, or the Watch ends the workout.
    func watchLeftOpen() async {
        while let due = session.leftOpenDate() {
            let wait = due.timeIntervalSinceNow
            guard wait > 0 else {
                if leftOpenWatch?.canAsk == true, asked == nil {
                    _ = askIfDone()
                }
                return
            }
            withdrawQuestion()
            guard await (try? Task.sleep(for: .seconds(wait))) != nil else { return }
        }
        withdrawQuestion()
    }

    private func withdrawQuestion() {
        guard asked?.isLeftOpen == true else { return }
        endQuestion = nil
        pushedEnd?.wrappedValue = nil
    }
}

struct LeftOpenWatch: Equatable {
    let session: WorkoutSession.ID
    let sets: Int
    let count: SetCount?
    let pausedAt: Date?
    let keptGoingAt: Date?
    /// Whether nothing else is up that the question would have to cover.
    let canAsk: Bool
}
