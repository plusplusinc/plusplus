#if os(iOS)
import SwiftUI

/// The Level filter's sheet, a chip sheet's frame (`FilterSheetFrame`) but as tall as its
/// controls, laid out as Length's are (`LengthSheet`): shortcuts on one row, and under them a
/// slider with two ends (`RangeSlider`), the level of the exercise being swapped in green on its
/// scale. A shortcut sets both ends and lights while they read its range; tapping the lit one
/// turns the filter off, both ends out to the scale's. Every change applies at once, behind the
/// sheet.
public struct LevelSheet: View {
    let shortcuts: [String]
    /// Each shortcut's words as VoiceOver reads them, its range with them: "Harder, 3 to 5".
    let spokenShortcuts: [String]
    /// The shortcut the slider reads, if any.
    let lit: Int?
    let scale: ClosedRange<Int>
    @Binding var range: ClosedRange<Int>
    let marked: Int?
    let onShortcut: (Int) -> Void
    let onDone: () -> Void

    public init(
        shortcuts: [String],
        spokenShortcuts: [String],
        lit: Int?,
        scale: ClosedRange<Int>,
        range: Binding<ClosedRange<Int>>,
        marked: Int?,
        onShortcut: @escaping (Int) -> Void,
        onDone: @escaping () -> Void,
    ) {
        self.shortcuts = shortcuts
        self.spokenShortcuts = spokenShortcuts
        self.lit = lit
        self.scale = scale
        _range = range
        self.marked = marked
        self.onShortcut = onShortcut
        self.onDone = onDone
    }

    public var body: some View {
        FilterSheetFrame(title: "Level", fitsContent: true, onDone: onDone) { controls }
            .sensoryFeedback(.picked, trigger: range)
    }

    var controls: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            PresetChips(
                presets: shortcuts,
                spoken: spokenShortcuts,
                lit: lit,
                onPreset: onShortcut,
            )
            // Touching, as `LengthSheet`'s.
            .padding(-Spacing.xs)
            RangeSlider(
                scale: scale,
                range: $range,
                marked: marked,
                lowest: "Easiest",
                highest: "Hardest",
            )
        }
    }
}

#Preview {
    @Previewable @State var range = 3 ... 5
    Color.pp(.background)
        .sheet(isPresented: .constant(true)) {
            LevelSheet(
                shortcuts: ["Easier", "Same", "Harder"],
                spokenShortcuts: ["Easier, 1", "Same, 2", "Harder, 3 to 5"],
                lit: range == 3 ... 5 ? 2 : nil,
                scale: 1 ... 5,
                range: $range,
                marked: 2,
                onShortcut: { _ in range = 3 ... 5 },
                onDone: { },
            )
        }
}
#endif
