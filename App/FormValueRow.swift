import DesignSystem
import SwiftUI

/// A row of `ExerciseForm` reading its value in secondary text, as Kind and Measure read theirs
/// (`ExerciseFormKindSection`). The system's own gray for it is fainter, 3.3:1 on the row in light.
struct FormValueRow: View {
    let title: LocalizedStringKey
    let value: String
    /// Whether the title is one word too long for its line at the largest text size, where it
    /// would be hyphenated; it shrinks a little to stay whole instead, as the drawer's places do.
    let isLongWord: Bool

    init(_ title: LocalizedStringKey, _ value: String, isLongWord: Bool = false) {
        self.title = title
        self.value = value
        self.isLongWord = isLongWord
    }

    var body: some View {
        LabeledContent {
            Text(value).foregroundStyle(.pp(.textSecondary))
        } label: {
            Text(title)
                .lineLimit(isLongWord ? 1 : nil)
                .minimumScaleFactor(isLongWord ? 0.7 : 1)
        }
    }
}
