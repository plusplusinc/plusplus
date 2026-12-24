import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// What an exercise's plan asks for next time, on the screen after a workout, under the row of one
/// done at other numbers than planned: "Planned" and "You did", which set its numbers in a tap
/// (`PlanChoice`), and the numbers, always showing and always there to change, as tiles side by
/// side that open what the exercise's own sheet has (`PlanValueRow`, `ValueTiles`). An exercise
/// in the workout twice has a choice for each. Every change is saved as it is made, a ruler's
/// drag at the lift and as it comes to rest; one tile on the screen is open at a time.
struct NextTime: View {
    let session: AppSession
    let finished: FinishedWorkout
    /// The exercise's, one for each of its rows.
    let differences: [PlanDifference]
    @Binding var open: NextNumber?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            ForEach(differences) { difference in
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    Text("Next time")
                        .font(.ppCaption)
                        .foregroundStyle(.pp(.textSecondary))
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
                    if let item = finished.next.exercises.first(where: { $0.id == difference.id }) {
                        NextNumbers(
                            // Read afresh: a change can follow another before this redraws.
                            item: Binding {
                                session.finished?.next.exercises
                                    .first { $0.id == item.id } ?? item
                            } set: { changed in
                                session.setNext(difference.id, changed.plan)
                            },
                            parts: finished.partsToSet(of: difference.id),
                            partners: finished.workout.partnerNames(of: difference.id),
                            goesInRounds: finished.workout.goesInRounds(difference.id),
                            open: $open,
                        )
                    }
                }
            }
        }
    }
}

/// One number of an exercise for next time, by which its tile is found on the screen.
struct NextNumber: Hashable {
    let row: WorkoutExercise.ID
    let part: PlanPart
}

/// An exercise's numbers for next time, a tile for each.
private struct NextNumbers: View {
    /// The row as next time has it; a change to its plan is next time's.
    @Binding var item: WorkoutExercise
    let parts: [PlanPart]
    /// The names of the exercises in a superset with it, which share its round count, or nil.
    let partners: String?
    let goesInRounds: Bool
    @Binding var open: NextNumber?

    /// The row as a ruler's drag has it, until the drag lifts: each change is a store write.
    @State private var hold = RulerHold<WorkoutExercise>()
    @Environment(\.showInScroll) private var showInScroll
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ValueTiles(count: parts.count) {
            ForEach(parts, id: \.self) { part in
                row(part)
                    .environment(\.valueTileID, NextNumber(row: item.id, part: part))
            }
        }
        .onChange(of: item) { hold.landed() }
        // Left while a ruler coasts: what it showed last is saved.
        .onDisappear { rulerMoved(.resting) }
    }

    private func row(_ part: PlanPart) -> some View {
        // In a superset, sets are rounds, shared with its partners, as in the exercise's sheet.
        let partners = part == .sets ? partners : nil
        let number = NextNumber(row: item.id, part: part)
        return PlanValueRow(
            item: held,
            part: part,
            label: partners == nil ? nil : "Rounds",
            note: partners.map { "Shared with \($0)" },
            spokenValue: partners.map { _ in item.value(of: part, locale: locale) },
            isOpen: open == number,
            onToggle: { toggle(number) },
            onRulerMotion: rulerMoved,
            bySet: .init(word: WorkoutExercise.progressWord(inRounds: goesInRounds)) { change in
                // With Reduce Motion the sets' lines take their places at once.
                move(reduceMotion ? nil : .roll, to: number, change)
            },
        )
    }

    private func toggle(_ number: NextNumber) {
        guard open != number else {
            withAnimation(.tapChange) { open = nil }
            return
        }
        move(.tapChange, to: number) { open = number }
    }

    /// Makes `change`, which makes the stepper of `number` taller, then scrolls only as far
    /// as it takes to show all of it and its tile, clear of the heart rate and of Done.
    private func move(_ motion: Animation?, to number: NextNumber, _ change: () -> Void) {
        withAnimation(motion) {
            change()
        } completion: {
            guard open == number else { return }
            showInScroll(number)
        }
    }

    private var held: Binding<WorkoutExercise> {
        Binding {
            hold.row(over: item)
        } set: { changed in
            if let changed = hold.change(changed, stored: hold.current(item)) {
                item = changed
            }
        }
    }

    private func rulerMoved(_ motion: RulerMotion) {
        if let row = hold.move(motion, over: item) {
            item = row
        }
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
