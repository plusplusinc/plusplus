import DesignSystem
import SwiftUI
import WorkoutStore

/// One set's own sheet, opened from its label on the current exercise's line or from the large
/// figures: its title "Set 2 of 3", the exercise sheet's rows for its reps and, where the
/// exercise holds one, its weight, at the set's own numbers, and under them one fixed sentence,
/// "Changes this set. The plan stays 10 × 35 lb.", whatever the set's state, but without its plan
/// for a set of an exercise swapped out since, which nothing plans. A change applies as
/// it is made, to that set alone; the row's plan stays. The sheet is as tall as what it holds, and
/// grows and shrinks with a row as it opens and closes, in the row's own motion.
///
/// Of a set done one side at a time, the rows change one side alone. With both to change, "Left"
/// and "Right" over the rows pick which (`SideChoice`), and the same number stays open from one
/// to the other; with one, as on the left before its log, the title names it, "Set 2 of 3, Left".
///
/// A logged set's numbers are purple, as in Log.
///
/// Last, "Un-log set" takes a logged set back, both its sides, or "Un-log left" the left while the
/// right is still to do (`UnlogOffer`), and closes the sheet.
struct SetSheet: View {
    /// A set to change, or a side of one.
    struct Editable: Identifiable {
        let id: PlannedSet
        /// The row at the set's numbers; a change to its plan is the set's change.
        @Binding var item: WorkoutExercise
        /// What it steps, in order: reps, time, or distance, and weight.
        let parts: [PlanPart]
        /// Whether it is done, its numbers purple.
        let isLogged: Bool
    }

    let title: String
    /// The set, or its sides to change, left then right.
    let sets: [Editable]
    /// The row's plan, as the last line states it: "10 × 35 lb"; nil for a part already done
    /// before a swap (`WorkoutParts.planned(by:)`), which has none.
    let plan: String?
    /// The set, on its side, and the number it opens on.
    let opensOn: (set: PlannedSet, part: PlanPart)
    /// What its last button takes back, "Un-log set"; no button where nothing of it is logged.
    let unlogOffer: UnlogOffer?
    let onUnlog: (PlannedSet) -> Void

    @State private var open: PlanPart?
    /// The side picked; nil before one is.
    @State private var picked: PlannedSet?
    @State private var isUnlogging = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var shown: Editable? {
        let set = picked ?? opensOn.set
        return sets.first { $0.id == set } ?? sets.first
    }

    var body: some View {
        FittingSheet(title: fullTitle) { content }
            .onAppear { open = opensOn.part }
    }

    private var fullTitle: String {
        guard sets.count == 1, let side = sets[0].id.side else { return title }
        return "\(title), \(side.text)"
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            if let shown {
                if sets.count > 1 {
                    SideChoice(
                        sets.map { .init(id: $0.id, item: $0.item, locale: locale) },
                        picked: shown.id,
                        pick: pick,
                    )
                }
                SetValueRows(
                    item: shown.$item,
                    parts: shown.parts,
                    isLogged: shown.isLogged,
                    open: $open,
                    isGoing: isUnlogging,
                )
                // Each side's own, so a ruler still coasting lands on the side it was moved
                // on, and never on the one picked since.
                .id(shown.id)
                .transition(.identity)
            }
            Text(footnote)
                .font(.ppCaption)
                .foregroundStyle(.pp(.textSecondary))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.top, Spacing.xs)
            if let unlogOffer {
                unlogButton(unlogOffer)
            }
        }
    }

    private var footnote: AttributedString {
        guard let plan else { return AttributedString("Changes this set.") }
        return .monoNumbers("Changes this set. The plan stays \(plan).", font: .ppCaptionNumber)
    }

    /// Asks nothing first: the set can be logged again.
    private func unlogButton(_ offer: UnlogOffer) -> some View {
        Button(offer.text) {
            isUnlogging = true
            dismiss()
            onUnlog(offer.set)
        }
        .buttonStyle(.widePill)
        .padding(.top, Spacing.sm)
        .accessibilityIdentifier("setSheet.unlog")
    }

    private func pick(_ side: PlannedSet) {
        withAnimation(reduceMotion ? nil : .quickChange) {
            picked = side
            // A side not yet timed has no time to step.
            if let part = open, let parts = sets.first(where: { $0.id == side })?.parts,
               !parts.contains(part)
            {
                open = parts.first
            }
        }
    }
}

/// The rows that step one set's numbers. A ruler's drag sends its value at the lift and as it
/// comes to rest, not on every tick.
struct SetValueRows: View {
    @Binding var item: WorkoutExercise
    let parts: [PlanPart]
    let isLogged: Bool
    @Binding var open: PlanPart?
    /// Whether the set is being taken back: a ruler still coasting then sends nothing, or the set,
    /// up again, would hold its value in place of the plan's.
    var isGoing = false

    /// The row as a ruler's drag has it, until the drag lifts: each change is a store write and
    /// a message to the Watch, and neither queue drops the older ones.
    @State private var hold = RulerHold<WorkoutExercise>()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            ForEach(parts, id: \.self) { part in
                PlanValueRow(
                    item: held,
                    part: part,
                    isOpen: open == part,
                    isDone: isLogged,
                    onToggle: {
                        withAnimation(reduceMotion ? nil : .tapChange) {
                            open = open == part ? nil : part
                        }
                    },
                    onRulerMotion: rulerMoved,
                )
            }
        }
        .onChange(of: item) { hold.landed() }
        // Swiped down, or the other side picked, while a ruler coasts: what it showed last goes
        // out.
        .onDisappear { rulerMoved(.resting) }
    }

    /// The row as shown: a ruler's drag lands in the sheet until it lifts, a step goes out at
    /// once.
    private var held: Binding<WorkoutExercise> {
        Binding { hold.row(over: item) } set: { changed in
            if let changed = hold.change(changed, stored: hold.current(item)) {
                item = changed
            }
        }
    }

    /// A drag's value goes out at the lift and again as the ruler comes to rest, over the set's
    /// numbers as they are then: the Watch's crown may have turned the other one meanwhile.
    private func rulerMoved(_ motion: RulerMotion) {
        if let row = hold.move(motion, over: item), !isGoing {
            item = row
        }
    }
}

extension SideChoice.Side where ID == PlannedSet {
    /// A side to pick, at the numbers `item` is constant at.
    init(id: PlannedSet, item: WorkoutExercise, locale: Locale) {
        let numbers = item.plannedNumbers(round: 1)
        self.init(
            id: id,
            name: id.side?.text ?? "",
            numbers: numbers.planText(locale: locale),
            spoken: numbers.spoken(locale: locale),
        )
    }
}
