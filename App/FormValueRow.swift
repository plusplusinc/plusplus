import DesignSystem
import SwiftUI

/// A row of `ExerciseForm` reading its value in secondary text, as Kind and Measure read theirs
/// (`ExerciseFormKindSection`). The system's own gray for it is fainter, 3.3:1 on the row in light.
struct FormValueRow: View {
    let title: LocalizedStringKey
    let value: String

    init(_ title: LocalizedStringKey, _ value: String) {
        self.title = title
        self.value = value
    }

    var body: some View {
        LabeledContent(title) {
            Text(value).foregroundStyle(.pp(.textSecondary))
        }
    }
}
