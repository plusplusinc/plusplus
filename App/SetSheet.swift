import DesignSystem
import SwiftUI
import WorkoutStore

/// One set's own sheet, opened from its label on the current exercise's line or from the large
/// figures: its title "Set 2 of 3", the exercise sheet's rows for its reps and, where the
/// exercise holds one, its weight, at the set's own numbers, and under them one fixed sentence,
/// "Changes this set. The plan stays 10 × 35 lb.", whatever the set's state; on the screen after
/// a workout, whose own cards say what the plan becomes, "Changes this set in Log." instead. A
/// change applies as it is made, to that set alone; the row's plan stays. That screen's "Something
/// else…" opens it too, over a whole plan: its sets as well, and each number Constant or Variable
/// (`sets`), as in the exercise's own sheet. A ruler's drag sends its value at the
/// lift and as it comes to rest, not on every tick. The sheet is as tall as what it holds, and
/// grows and shrinks with a row as it opens and closes, in the row's own motion.
struct SetSheet: View {
    /// The row at the set's numbers; a change to its plan is the set's change.
    @Binding var item: WorkoutExercise
    let title: String
    /// What it steps, in order: reps or time, and weight.
    let parts: [PlanPart]
    /// The sentence under the rows: what a change here changes.
    let footnote: String
    /// Nil opens it with every row closed.
    let opensOn: PlanPart?
    /// How a whole plan's sets read; nil for one set.
    var sets: Sets?

    struct Sets {
        /// What a set is called: "Set", or "Round" in a superset of more than one.
        let word: String
        /// The names of the exercises that share its rounds, or nil.
        let partners: String?
    }

    @State private var open: PlanPart?
    /// The row as a ruler's drag has it, until the drag lifts: each change is a store write and
    /// a message to the Watch, and neither queue drops the older ones.
    @State private var hold = RulerHold<WorkoutExercise>()
    @State private var fitted = SheetFit()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
            Text(AttributedString.monoNumbers(footnote, font: .ppCaptionNumber))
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
        // In a superset, sets are rounds, shared with its partners, as in the exercise's sheet.
        let partners = part == .sets ? sets?.partners : nil
        return PlanValueRow(
            item: held,
            part: part,
            label: partners == nil ? nil : "Rounds",
            note: partners.map { "Shared with \($0)" },
            spokenValue: partners.map { _ in item.value(of: part, locale: locale) },
            isOpen: open == part,
            onToggle: {
                withAnimation(.tapChange) {
                    open = open == part ? nil : part
                }
            },
            onRulerMotion: rulerMoved,
            bySet: sets.map { sets in
                .init(word: sets.word) { change in
                    withAnimation(reduceMotion ? nil : .tapChange, change)
                }
            },
        )
    }

    /// The row as shown: a ruler's drag lands in the sheet until it lifts, a step goes out at
    /// once.
    private var held: Binding<WorkoutExercise> {
        Binding {
            hold.shown(item)
        } set: { changed in
            if let changed = hold.change(changed, stored: item) {
                item = changed
            }
        }
    }

    /// A drag's value goes out at the lift and again as the ruler comes to rest, whole: what goes
    /// out is the set's numbers alone, so nothing else on the row is written over.
    private func rulerMoved(_ motion: RulerMotion) {
        if let edit = hold.move(motion) {
            item = edit.to
        }
    }
}
