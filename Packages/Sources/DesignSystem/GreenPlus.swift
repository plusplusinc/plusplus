import SwiftUI

/// The green + before the words of a row or button that makes or adds something, which say what:
/// VoiceOver skips it.
struct GreenPlus: View {
    var body: some View {
        Image(systemName: "plus")
            .fontWeight(.semibold)
            .foregroundStyle(.pp(.accentThin))
            .accessibilityHidden(true)
    }
}

#Preview {
    HStack(spacing: Spacing.sm) {
        GreenPlus()
        Text("Add workout")
            .foregroundStyle(.pp(.textPrimary))
    }
    .font(.ppWorkoutName)
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
