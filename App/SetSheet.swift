import DesignSystem
import SwiftUI
import WorkoutStore

/// One set's own sheet, opened from its label on the current exercise's line or from the large
/// figures: its title "Set 2 of 3", the exercise sheet's rows for its reps and, where the
/// exercise holds one, its weight, at the set's own numbers, and under them one fixed sentence,
/// "Changes this set. The plan stays 10 × 35 lb.", whatever the set's state. A change applies as
/// it is made, to that set alone; the row's plan stays. The sheet is as tall as what it holds, and
/// grows and shrinks with a row as it opens and closes, in the row's own motion.
///
/// Of a set done one side at a time, the rows change one side alone. With both to change, "Left"
/// and "Right" over the rows pick which (`SideChoice`), and the same number stays open from one
/// to the other; with one, as on the left before its log, the title names it, "Set 2 of 3 · Left".
struct SetSheet: View {
    /// A set to change, or a side of one.
    struct Editable: Identifiable {
        let id: PlannedSet
        /// The row at the set's numbers; a change to its plan is the set's change.
        @Binding var item: WorkoutExercise
        /// What it steps, in order: reps, time, or distance, and weight.
        let parts: [PlanPart]
    }

    let title: String
    /// The set, or its sides to change, left then right.
    let sets: [Editable]
    /// The row's plan, as the last line states it: "10 × 35 lb".
    let plan: String
    /// The set, on its side, and the number it opens on.
    let opensOn: (set: PlannedSet, part: PlanPart)

    @State private var open: PlanPart?
    /// The side picked; nil before one is.
    @State private var picked: PlannedSet?
    @State private var fitted = SheetFit()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var shown: Editable? {
        let set = picked ?? opensOn.set
        return sets.first { $0.id == set } ?? sets.first
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                content
            }
            .scrollBounceBehavior(.basedOnSize)
            .onScrollGeometryChange(for: CGFloat?.self, of: fittingHeight) { _, height in
                fit(height)
            }
            .background(Color.pp(.background))
            .navigationTitle(fullTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
        }
        .onAppear { open = opensOn.part }
        .sheetFits(fitted)
        .presentationDragIndicator(.visible)
        .sheetGround()
    }

    private var fullTitle: String {
        guard sets.count == 1, let side = sets[0].id.side else { return title }
        return "\(title) · \(side.text)"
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
                SetValueRows(item: shown.$item, parts: shown.parts, open: $open)
                    // Each side's own, so a ruler still coasting lands on the side it was moved
                    // on, and never on the one picked since.
                    .id(shown.id)
                    .transition(.identity)
            }
            Text(AttributedString.monoNumbers(
                "Changes this set. The plan stays \(plan).",
                font: .ppCaptionNumber,
            ))
            .font(.ppCaption)
            .foregroundStyle(.pp(.textSecondary))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.top, Spacing.xs)
        }
        .padding(Spacing.md)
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

    /// The height inside the sheet's safe area that fits its content: the bar's, which insets the
    /// scroll view, and the content's. Nothing here is the sheet's own height, which differs
    /// from its scroll view's for a layout pass as it changes, and fitted by the two it went to
    /// a height neither asked for. Nil before the scroll view has its room.
    private func fittingHeight(_ geometry: ScrollGeometry) -> CGFloat? {
        guard geometry.containerSize.height > 0 else { return nil }
        return geometry.contentSize.height + geometry.contentInsets.top
    }

    /// Takes the sheet to `height`: at once the first time, before it has risen far, then in the
    /// motion of the row that opened or closed. The content's size is the open row's from the
    /// first frame of its animation, so the sheet moves with it.
    private func fit(_ height: CGFloat?) {
        guard let height else { return }
        withAnimation(fitted.height == nil ? nil : .tapChange) {
            fitted.move(to: height)
        }
    }
}

/// The rows that step one set's numbers. A ruler's drag sends its value at the lift and as it
/// comes to rest, not on every tick.
private struct SetValueRows: View {
    @Binding var item: WorkoutExercise
    let parts: [PlanPart]
    @Binding var open: PlanPart?

    /// The row as a ruler's drag has it, until the drag lifts: each change is a store write and
    /// a message to the Watch, and neither queue drops the older ones.
    @State private var hold = RulerHold<WorkoutExercise>()

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            ForEach(parts, id: \.self) { part in
                PlanValueRow(
                    item: held,
                    part: part,
                    isOpen: open == part,
                    onToggle: {
                        withAnimation(.tapChange) {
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
        if let row = hold.move(motion, over: item) {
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
