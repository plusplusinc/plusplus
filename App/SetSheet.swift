import DesignSystem
import SwiftUI
import WorkoutStore

/// One set's own sheet, opened from its label on the current exercise's line or from the large
/// figures: its title "Set 2 of 3", the exercise sheet's rows for its reps and, where the
/// exercise holds one, its weight, at the set's own numbers, and under them one fixed sentence,
/// "Changes this set. The plan stays 10 × 35 lb.", whatever the set's state. A change applies
/// as it is made, to that set alone; the row's plan stays. A ruler's drag sends its value at the
/// lift and as it comes to rest, not on every tick. The sheet is as tall as what it holds, and
/// grows and shrinks with a row as it opens and closes, in the row's own motion.
struct SetSheet: View {
    /// The row at the set's numbers; a change to its plan is the set's change.
    @Binding var item: WorkoutExercise
    let title: String
    /// The row's plan, as the last line states it: "10 × 35 lb".
    let plan: String
    let opensOn: PlanPart

    @State private var open: PlanPart?
    /// The row as a ruler's drag has it, until the drag lifts.
    @State private var dragged: WorkoutExercise?
    /// The height that fits the content, once measured; the system's medium until then.
    @State private var detent = PresentationDetent.medium
    @State private var isFitted = false
    /// The sheet's height inside its safe area, which a `.height` detent measures.
    @State private var sheetHeight: CGFloat = 0
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    private var shown: WorkoutExercise {
        dragged ?? item
    }

    private var parts: [PlanPart] {
        item.plannedNumbers.weight == nil ? [.target] : [.target, .weight]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                content
            }
            .scrollBounceBehavior(.basedOnSize)
            .onScrollGeometryChange(for: CGFloat.self, of: overflow) { _, overflow in
                fit(overflow)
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
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { sheetHeight = $0 }
        .presentationDetents([detent], selection: $detent)
        .presentationDragIndicator(.visible)
        .sheetGround()
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            ForEach(parts, id: \.self) { part in
                valueRow(part)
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

    /// How much taller the content is than the room between the bar and the sheet's foot, or,
    /// less than zero, how much shorter. In a sheet the scroll view's container already excludes
    /// the bar and the home indicator, so the sheet's height plus this fits the content.
    private func overflow(_ geometry: ScrollGeometry) -> CGFloat {
        geometry.contentSize.height - geometry.containerSize.height
    }

    /// Takes the sheet to the height that fits its content: at once the first time, before it
    /// has risen far, then in the motion of the row that opened or closed. The content's size is
    /// the open row's from the first frame of its animation, so the sheet moves with it.
    private func fit(_ overflow: CGFloat) {
        // A scroll view lays out and rests on fractions of a point.
        guard abs(overflow) > 1, sheetHeight > 0 else { return }
        let height = sheetHeight + overflow
        guard isFitted else {
            isFitted = true
            detent = .height(height)
            return
        }
        withAnimation(.tapChange) {
            detent = .height(height)
        }
    }

    private func valueRow(_ part: PlanPart) -> some View {
        let isOpen = open == part
        let ruler = ruler(for: part)
        return ValueRow(
            label: shown.label(of: part),
            value: isOpen && ruler != nil
                ? shown.dialedValue(of: part, locale: locale)
                : shown.value(of: part, locale: locale),
            number: shown.amount(of: part),
            spokenValue: shown.spokenValue(of: part, locale: locale),
            isOpen: isOpen,
            canDecrease: shown.canStep(part, by: .down),
            canIncrease: shown.canStep(part, by: .up),
            onToggle: {
                withAnimation(.tapChange) {
                    open = open == part ? nil : part
                }
            },
            onStep: { key in item.step(part, by: key == .increase ? .up : .down) },
            ruler: ruler,
            accessory: EmptyView?.none,
            footer: EmptyView?.none,
        )
    }

    /// The weight's ruler, as the exercise sheet's; held in the sheet while dragged.
    private func ruler(for part: PlanPart) -> ValueRuler? {
        guard part == .weight, let amount = shown.plan.weight?.amount,
              let range = shown.weightRange
        else { return nil }
        let locale = locale
        return ValueRuler(
            value: amount,
            range: range,
            label: { $0.formatted(.number.precision(.fractionLength(0 ... 1)).locale(locale)) },
            onChange: { amount in
                var changed = shown
                changed.setWeight(amount)
                dragged = changed
            },
        )
        .onMotionChange { motion in
            guard motion != .dragging, let dragged else { return }
            item = dragged
            if motion == .resting {
                self.dragged = nil
            }
        }
    }
}
