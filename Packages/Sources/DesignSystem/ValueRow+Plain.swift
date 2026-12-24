import SwiftUI

extension ValueRow where Accessory == EmptyView, Footer == EmptyView {
    /// A row with nothing under its stepper or its fill.
    public init(
        label: String,
        note: String? = nil,
        value: RowValue,
        number: Double? = nil,
        tag: String? = nil,
        showsTag: Bool = true,
        spokenValue: String,
        isOpen: Bool,
        canDecrease: Bool,
        canIncrease: Bool,
        onToggle: @escaping () -> Void,
        onStep: @escaping (StepKey) -> Void,
    ) {
        self.init(
            label: label,
            note: note,
            value: value,
            number: number,
            tag: tag,
            showsTag: showsTag,
            spokenValue: spokenValue,
            isOpen: isOpen,
            canDecrease: canDecrease,
            canIncrease: canIncrease,
            onToggle: onToggle,
            onStep: onStep,
            accessory: nil,
            footer: nil,
        )
    }
}
