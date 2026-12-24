import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// One exercise of a finished workout, pushed from its row (`FinishedWorkoutView`): the
/// workout's heart rate, where there is any, with the exercise's part of it lit and its sets
/// there to go through; and each set with its numbers in purple and, where they went over or
/// under the plan, an arrow and the plan's own. A tap on a set opens it to put it right
/// (`SetSheet`), in Log and, right after Finish, in a plan that took what was done.
struct ExerciseSetsScreen: View {
    let session: AppSession
    let id: WorkoutSession.ID
    let exerciseID: Exercise.ID
    let place: FinishedWorkoutView.Place
    /// The workout with its heart rate, as its page has it.
    let heartRate: FinishedWorkout?

    @State private var fixing: ReviewedSet?
    @State private var picked: HeartRateTrace.Mark?
    @Environment(\.locale) private var locale

    private var exercises: [LoggedExercise] {
        session.finishedWorkoutSession(id)?.loggedExercises(in: session.exercises) ?? []
    }

    private var exercise: LoggedExercise? {
        exercises.first { $0.id == exerciseID }
    }

    var body: some View {
        let sets = exercise?.sets(locale: locale) ?? []
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                if let trace {
                    HeartRateChart(
                        trace,
                        lit: exerciseID,
                        picked: picked,
                        picksOnly: exerciseID,
                    ) { picked = $0 }
                }
                VStack(alignment: .leading, spacing: 0) {
                    if sets.contains(where: { $0.row != nil }) {
                        Text("Tap a set to fix it.")
                            .font(.ppRowDetail)
                            .foregroundStyle(.pp(.textSecondary))
                            .padding(.bottom, Spacing.xs)
                    }
                    ForEach(sets) { set in
                        row(set)
                            .overlay(alignment: .bottom) { RowLine() }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Spacing.md)
            .padding(.top, Spacing.md)
            .padding(.bottom, Spacing.xl)
        }
        .background { Color.pp(.background).ignoresSafeArea() }
        .navigationTitle(exercise?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $fixing) { sheet($0) }
    }

    private var trace: HeartRateTrace? {
        guard let heartRate else { return nil }
        return HeartRateTrace(
            heartRate,
            exercises: exercises,
            beats: heartRate.exerciseHeartRates(),
            locale: locale,
        )
    }

    private func row(_ set: ReviewedSet) -> some View {
        ReviewSetRow(
            set.title,
            done: set.done,
            planned: set.planned,
            standings: (set.isMore ? [.more] : []) + (set.isLess ? [.less] : []),
            spoken: set.spoken,
            open: set.row == nil ? nil : { fixing = set },
        )
    }

    @ViewBuilder
    private func sheet(_ fixing: ReviewedSet) -> some View {
        if let row = fixing.row, let part = fixing.parts.first {
            SetSheet(
                item: Binding {
                    // Read afresh: a change can follow another before this redraws.
                    exercise?.sets(locale: locale).first { $0.id == fixing.id }?.row ?? row
                } set: { changed in
                    let numbers = changed.plannedNumbers(round: 1)
                    switch place {
                    case .afterFinish: session.correct(fixing.id, to: numbers)
                    case .log: session.correct(fixing.id, to: numbers, inLog: id)
                    }
                },
                title: fixing.title,
                parts: fixing.parts,
                plan: nil,
                opensOn: part,
            )
        }
    }
}
