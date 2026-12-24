import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// What an exercise's plan asks for next time, right after a workout, under its sets
/// (`OpenedExercise`): the numbers, always there to change, whether or not it was done as planned
/// (`NumberTiles`); and over them, only while what was done differs from the plan, "Planned" and
/// "You did", which set the numbers in a tap (`PlanChoice`). An exercise in the workout twice has
/// each row's.
struct NextTime: View {
    let session: AppSession
    let finished: FinishedWorkout
    let exercise: Exercise.ID
    @Binding var editor: OpenedExercise.Editor?

    /// A tile, as the page knows it to scroll to.
    private struct TileID: Hashable {
        let row: WorkoutExercise.ID
        let part: PlanPart
    }

    @Environment(\.pageScroll) private var pageScroll
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let differences = finished.differences(of: exercise, locale: locale)
        VStack(alignment: .leading, spacing: Spacing.md) {
            ForEach(finished.rowsToSet(of: exercise), id: \.self) { row in
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    Text("Next time")
                        .font(.ppRowDetail)
                        .foregroundStyle(.pp(.textSecondary))
                        .accessibilityAddTraits(.isHeader)
                    if let difference = differences.first(where: { $0.id == row }) {
                        choice(difference)
                            .transition(.opacity)
                    }
                    if let item = finished.next.exercises.first(where: { $0.id == row }) {
                        numbers(item)
                    }
                }
                // As a set put right comes to match its plan, or no longer does.
                .animation(
                    reduceMotion ? nil : .unfold,
                    value: differences.contains { $0.id == row },
                )
            }
        }
    }

    private func choice(_ difference: PlanDifference) -> some View {
        PlanChoice(
            difference.name,
            parts: difference.parts.map(PlanChoice.Part.init),
            lit: finished.preset(of: difference.id).map(PlanChoice.Preset.init),
        ) { preset in
            // With Reduce Motion the pill takes its place at once.
            withAnimation(reduceMotion ? nil : .quickChange) {
                session.adopt(difference.id, preset == .done)
            }
        }
    }

    private func numbers(_ item: WorkoutExercise) -> some View {
        let row = item.id
        return NumberTiles(
            // Read afresh: a change can follow another before this redraws.
            item: Binding {
                session.finished?.next.exercises.first { $0.id == row } ?? item
            } set: { changed in
                session.setNext(row, changed.plan)
            },
            parts: finished.partsToSet(of: row),
            open: editor.flatMap { editor in
                if case .next(row, let part) = editor { part } else { nil }
            },
            id: { TileID(row: row, part: $0) },
            partners: finished.workout.partnerNames(of: row),
            word: WorkoutExercise.progressWord(inRounds: finished.workout.goesInRounds(row)),
            onOpen: { part in
                editor = part.map { .next(row, $0) }
                pageScroll.fix(nil)
            },
        )
    }
}

extension PlanChoice.Preset {
    fileprivate init(_ preset: NextPreset) {
        self = switch preset {
        case .planned: .planned
        case .done: .done
        }
    }
}

extension PlanChoice.Part {
    fileprivate init(_ part: PlanDifference.Part) {
        self.init(
            planned: part.planned,
            done: part.done.map { .init($0.text, PlanStanding($0.against)) },
            unit: part.unit,
            standing: part.direction.map(PlanStanding.init),
        )
    }
}
