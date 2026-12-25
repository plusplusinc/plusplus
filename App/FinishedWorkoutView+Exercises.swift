import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// The exercises of a finished workout's page, each on its card.
extension FinishedWorkoutView {
    func exercises(
        _ logged: [LoggedExercise],
        of workoutSession: WorkoutSession,
        _ heartRate: FinishedHeartRate?,
    ) -> some View {
        let changes = session.log.map { log in
            Dictionary(
                log.exercises(of: workoutSession, in: session.exercises)
                    .map { ($0.exercise.id, $0.change) },
            ) { first, _ in first }
        } ?? [:]
        let groups = workout(of: workoutSession)?.supersets(in: logged) ?? logged.map { [$0] }
        let row = { (exercise: LoggedExercise, joins: Edge.Set) in
            self.row(
                exercise,
                change: changes[exercise.id],
                heartRate?.beats[exercise.id],
                joins: joins,
            )
        }
        return VStack(alignment: .leading, spacing: Spacing.sm) {
            ForEach(groups, id: \.first?.id) { group in
                if group.count > 1 {
                    SupersetRows {
                        ForEach(group) { exercise in
                            row(exercise, joins(exercise, in: group))
                        }
                    }
                    .padding(.top, Spacing.sm)
                } else {
                    ForEach(group) { row($0, []) }
                }
            }
            if place == .afterFinish, let notDone = finished?.notDoneText(locale: locale) {
                Text(notDone)
                    .font(.ppRowDetail)
                    .foregroundStyle(.pp(.textSecondary))
                    // In line with the cards' words.
                    .padding(.horizontal, Spacing.md)
                    .padding(.top, Spacing.sm)
            }
        }
    }

    /// The edges at which `exercise` meets another of its superset, `group`.
    private func joins(_ exercise: LoggedExercise, in group: [LoggedExercise]) -> Edge.Set {
        var edges: Edge.Set = []
        if exercise.id != group.first?.id {
            edges.insert(.top)
        }
        if exercise.id != group.last?.id {
            edges.insert(.bottom)
        }
        return edges
    }

    private func row(
        _ exercise: LoggedExercise,
        change: Change?,
        _ heartRate: HeartRateBeats.Exercise?,
        joins: Edge.Set,
    ) -> some View {
        let finished = place == .afterFinish ? finished : nil
        let next = finished?.nextText(of: exercise.id, locale: locale)
        let standing = finished.map { $0.planNote(of: exercise, locale: locale) }
            ?? change?.note(locale: locale)
        let spoken = [
            exercise.spoken(
                change: change,
                showsPlan: place == .afterFinish,
                plannedSets: finished?.setsPlanned(of: exercise),
                locale: locale,
            ),
            next.map { "Next time \($0.spoken)" },
            heartRate?.spoken(locale: locale),
        ]
        .compactMap(\.self)
        .joined(separator: ". ")
        return ExerciseRow(
            name: exercise.name,
            figures: exercise.doneText(locale: locale),
            note: next.map { .quiet("Next time \($0.text)") }
                ?? standing.flatMap { ExerciseNote($0, in: place) },
            spoken: spoken,
            joins: joins,
        ) {
            opened = OpenedExercise(id: exercise.id)
        }
    }
}

extension ExerciseNote {
    /// Less than the plan asked for is yellow; less than last time, which nobody asked for, gray.
    fileprivate init?(_ note: StandingNote, in place: FinishedWorkoutView.Place) {
        switch note.against {
        case .same: return nil
        case .more: self = .more(note.text)
        case .less: self = place == .log ? .quiet(note.text) : .less(note.text)
        }
    }
}
