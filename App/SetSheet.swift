import DesignSystem
import SwiftUI
import WorkoutStore

/// One set's own sheet, opened from its label on the current exercise's line or from the large
/// figures: its title "Set 2 of 3", the exercise sheet's rows for its reps and, where the
/// exercise holds one, its weight, at the set's own numbers, and under them one fixed sentence,
/// "Changes this set. The plan stays 10 × 35 lb.", whatever the set's state; on the screen after
/// a workout, whose own cards say what the plan becomes, "Changes this set in Log." instead. A
/// change applies
/// as it is made, to that set alone; the row's plan stays. A ruler's drag sends its value at the
/// lift and as it comes to rest, not on every tick. The sheet is as tall as what it holds, and
/// grows and shrinks with a row as it opens and closes, in the row's own motion.
struct SetSheet: View {
    /// The row at the set's numbers; a change to its plan is the set's change.
    @Binding var item: WorkoutExercise
    let title: String
    /// What it steps, in order: reps, time, or distance, and weight.
    let parts: [PlanPart]
    /// The row's plan, as the last line states it: "10 × 35 lb"; nil after the workout.
    let plan: String?
    let opensOn: PlanPart

    @State private var open: PlanPart?
    /// The row as a ruler's drag has it, until the drag lifts: each change is a store write and
    /// a message to the Watch, and neither queue drops the older ones.
    @State private var hold = RulerHold<WorkoutExercise>()
    @State private var fitted = SheetFit()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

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
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
        }
        .onAppear { open = opensOn }
        .onChange(of: item) { hold.landed() }
        // Swiped down while a ruler coasts: what it showed last goes out.
        .onDisappear { rulerMoved(.resting) }
        .sheetFits(fitted)
        .presentationDragIndicator(.visible)
        .sheetGround()
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            ForEach(parts, id: \.self) { part in
                valueRow(part)
            }
            Text(AttributedString.monoNumbers(
                plan.map { "Changes this set. The plan stays \($0)." }
                    ?? "Changes this set in Log.",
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

    private func valueRow(_ part: PlanPart) -> some View {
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

    /// The row as shown: a ruler's drag lands in the sheet until it lifts, a step goes out at
    /// once.
    private var held: Binding<WorkoutExercise> {
        Binding {
            var row = hold.current(item)
            row.plan = hold.edit?.plan(over: row.plan) ?? row.plan
            return row
        } set: { changed in
            if let changed = hold.change(changed, stored: hold.current(item)) {
                item = changed
            }
        }
    }

    /// A drag's value goes out at the lift and again as the ruler comes to rest, over the set's
    /// numbers as they are then: the Watch's crown may have turned the other one meanwhile.
    private func rulerMoved(_ motion: RulerMotion) {
        if let edit = hold.move(motion) {
            var row = item
            row.plan = edit.plan(over: item.plan)
            hold.wrote(row, over: item)
            item = row
        }
    }
}
