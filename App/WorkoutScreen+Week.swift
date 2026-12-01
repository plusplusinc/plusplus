import DesignSystem
import SwiftUI

extension WorkoutScreen {
    /// While this workout is up in the week plan (`AppSession.upLine(of:)`), one green line
    /// under its name, "Up today" or "Up next, since Tuesday", drawn close under it, the
    /// equipment below; no line on any other workout. It fades at Start, keeping its room so
    /// nothing below moves, and is gone once the workout is finished, no longer up.
    @ViewBuilder var upLine: some View {
        if let line = session.upLine(of: workout.id) {
            let isShown = phase == .idle
            Text(line)
                .font(.ppRowDetail)
                .foregroundStyle(.pp(.accent))
                .padding(.top, -Spacing.sm)
                .opacity(isShown ? 1 : 0)
                .animation(.snappy, value: isShown)
                .accessibilityHidden(!isShown)
                .accessibilityIdentifier("workout.up")
        }
    }
}
