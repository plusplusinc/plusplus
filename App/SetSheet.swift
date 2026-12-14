import DesignSystem
import SwiftUI
import WorkoutStore

/// One set's own sheet, opened from its label on the current exercise's line or from the large
/// figures: its title "Set 2 of 3", the exercise sheet's rows for its reps and, where the
/// exercise holds one, its weight, at the set's own numbers, and under them one fixed sentence,
/// "Changes this set. The plan stays 10 × 35 lb.", whatever the set's state. A change applies
/// as it is made, to that set alone; the row's plan stays. A ruler's drag sends its value at the
/// lift and as it comes to rest, not on every tick. One height, the taller row open, so it never
/// resizes.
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
    @State private var height: CGFloat = 0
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
            content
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
        .presentationDetents([.height(max(height, 1))])
        .presentationDragIndicator(.visible)
        .sheetGround()
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            ForEach(parts, id: \.self) { part in
                row(part)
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
        .frame(maxHeight: .infinity, alignment: .top)
        // Measured with the taller row open, unseen, so the sheet keeps one height.
        .background(alignment: .top) {
            tallest
                .hidden()
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { height = $0 + barRoom }
        }
    }

    /// The content with its tallest row open: the weight's, with its ruler.
    private var tallest: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            ForEach(parts, id: \.self) { part in
                valueRow(part, isOpen: part == parts.last)
            }
            Text(verbatim: "\(plan)\n").font(.ppCaption).padding(.top, Spacing.xs)
        }
        .padding(Spacing.md)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// The room the navigation bar takes over the content, the sheet's detent measuring the
    /// whole sheet.
    @ScaledMetric(relativeTo: .headline) private var barRoom: CGFloat = 56

    private func row(_ part: PlanPart) -> some View {
        valueRow(part, isOpen: open == part)
    }

    private func valueRow(_ part: PlanPart, isOpen: Bool) -> some View {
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
