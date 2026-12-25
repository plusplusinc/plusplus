import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// An exercise of a finished workout in its own sheet (`FinishedWorkoutView`): "What you did", its
/// sets as plain lines (`SetRecord`), and right after Finish, "Next time", what the workout asks
/// for then (`NextTime`). Edit, beside the first, swaps the sheet for the sets' own numbers to put
/// right (`EditSets`), and its checkmark comes back.
struct FinishedExerciseSheet: View {
    let session: AppSession
    let id: WorkoutSession.ID
    let place: FinishedWorkoutView.Place
    let exercise: Exercise.ID
    /// The workout just finished, where there is a next time to set.
    let finished: FinishedWorkout?
    let heartRate: HeartRateBeats.Exercise?

    @State private var isEditing = false
    /// The motion the sheet grows and shrinks in, as what it holds changes.
    @State private var motion = Animation.tapChange
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var logged: LoggedExercise? {
        session.finishedWorkoutSession(id)?.loggedExercises(in: session.exercises)
            .first { $0.id == exercise }
    }

    var body: some View {
        if let logged {
            let sets = logged.sets(locale: locale)
            FittingSheet(
                title: isEditing ? "Edit sets" : logged.name,
                motion: motion,
                onDone: isEditing ? { edit(false) } : nil,
            ) {
                // One over the other as they swap, from the top.
                ZStack(alignment: .top) {
                    if isEditing {
                        EditSets(sets: sets, stored: stored, correct: correct)
                            .transition(.opacity)
                    } else {
                        sections(logged, sets)
                            .transition(.opacity)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func sections(_ logged: LoggedExercise, _ sets: [ReviewedSet]) -> some View {
        // Well past the space from set to set, which no card's edge ends.
        VStack(alignment: .leading, spacing: Spacing.xl) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    GroupLabel("What you did")
                    if sets.contains(where: { !$0.editable.isEmpty }) {
                        Spacer()
                        editButton
                    }
                }
                SetRecord(sets.enumerated().map { index, set in record(set, number: index + 1) })
            }
            if let finished, !finished.rowsToSet(of: logged.id).isEmpty {
                NextTime(
                    session: session,
                    finished: finished,
                    exercise: logged.id,
                    animate: animate,
                )
            }
        }
    }

    private var editButton: some View {
        Button("Edit") { edit(true) }
            .font(.ppRowDetail.weight(.semibold))
            .foregroundStyle(.pp(.textPrimary))
            // Ends in line with the card's numbers, and takes a tap all around itself.
            .contentShape(.rect.inset(by: -Self.reach))
            .padding(.trailing, Spacing.md)
            .buttonStyle(.plain)
            .accessibilityHint("Changes these sets")
    }

    /// How far around Edit's word a tap still finds it.
    private static let reach = Touch.minimum / 3

    private func record(_ set: ReviewedSet, number: Int) -> SetRecord.Line {
        let beats = heartRate?.sets.first { $0.set == set.id }
        let isPlanned = place == .afterFinish
        return SetRecord.Line(
            id: number,
            title: set.title,
            beats: beats?.text(locale: locale),
            done: set.done,
            standings: isPlanned ? (set.isMore ? [.more] : []) + (set.isLess ? [.less] : []) : [],
            spoken: set.spoken + (isPlanned ? set.spokenPlan : "")
                + (beats.map { ", " + $0.spoken(locale: locale) } ?? ""),
        )
    }

    private func edit(_ isOn: Bool) {
        animate(.tapChange) { isEditing = isOn }
    }

    /// Makes `change` in `animation`, the sheet's height with it; at once with Reduce Motion.
    private func animate(_ animation: Animation, _ change: () -> Void) {
        motion = animation
        withAnimation(reduceMotion ? nil : animation, change)
    }

    /// Every set to put right as stored now: a change can follow another before this redraws.
    private func stored() -> [EditableSet] {
        logged?.sets(locale: locale).flatMap(\.editable) ?? []
    }

    private func correct(_ set: EditableSet) {
        let numbers = set.row.plannedNumbers(round: 1)
        switch place {
        case .afterFinish: session.correct(set.id, to: numbers)
        case .log: session.correct(set.id, to: numbers, inLog: id)
        }
    }
}
