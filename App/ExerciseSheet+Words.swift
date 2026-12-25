import DesignSystem
import SwiftUI
import WorkoutStore

/// What the exercise sheet says around its values: under a label, and about an automatic rest.
extension ExerciseSheet {
    func heartRateRow(isOpen: Bool, onToggle: @escaping () -> Void) -> some View {
        HeartRateRow(
            target: $item.plan.heartRateTarget,
            zones: heartRateZones,
            isOpen: isOpen,
            onToggle: onToggle,
        )
    }

    /// Inside an open rest, under its keys.
    func autoSwitch(_ isOn: Binding<Bool>) -> some View {
        Toggle("Auto", isOn: isOn)
            .font(.ppRowTitle)
            .foregroundStyle(.pp(.textPrimary))
            // The switch draws its track about 2 pt past its frame's trailing edge (measured on
            // iOS 27); this keeps the track itself as far from the row's edge as the label is.
            .padding(.trailing, Spacing.xxs)
    }

    /// Under an open rest: what automatic rest follows while it's on, and that a rest set by
    /// hand stays put while it's off. Both are laid out, the other one clear, so the footer keeps
    /// the taller one's height: the first step, which turns Auto off, moves nothing. Otherwise the
    /// sheet, scrolled to the open row, kept its end in view by sliding the row's keys from under
    /// the finger, and a second tap landed on the row and closed it.
    func restFooter(isAuto: Bool, of part: SheetPart) -> some View {
        let change = rounds?.change ?? [item].restChange
        // A sentence, so its time reads condensed ("1 min 35 sec"), open or closed.
        let seconds = Int(number(of: part))
        let time = WorkoutExercise.restInSentence(seconds, locale: locale)
        let spokenTime = WorkoutExercise.restInSentence(seconds, spoken: true, locale: locale)
        let held = "Stays at \(time) when you change \(change)."
        let spokenHeld = "Stays at \(spokenTime) when you change \(change)."
        return SwapKeepingHeight(showsFirst: isAuto) {
            Text(explanation)
        } second: {
            Text(held).accessibilityLabel(spokenHeld)
        }
    }

    /// What automatic rest follows.
    private var explanation: String {
        if rounds != nil {
            return "Auto rest follows the exercises in this superset."
        }
        return switch item.plan.target {
        case .reps:
            "Auto rest follows your reps and the exercise. Heavier sets rest longer."
        case .time:
            item.isVariable(.target) ? "Auto rest matches the longest set's time."
                : "Auto rest matches the set's time."
        case .distance:
            item.isVariable(.target) ? "Auto rest follows the longest set's distance."
                : "Auto rest follows the set's distance."
        }
    }

    /// What a part is for, in gray under its label, where the label alone doesn't say.
    func note(on part: SheetPart) -> String? {
        switch part {
        case .plan(.sets): partners.map { "Shared with \($0)" }
        case .plan(.rest): "After each set"
        case .plan(.target), .plan(.weight), .heartRate: nil
        case .restAfterRound:
            (rounds?.repeats == false ? "After the last exercise" : "After each round")
                + (partners.map { ", shared with \($0)" } ?? "")
        }
    }
}
