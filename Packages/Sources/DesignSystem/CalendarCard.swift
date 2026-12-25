#if os(iOS)
import SwiftUI

/// Whether the workouts coming are kept in Calendar: one row, "Add to Calendar" and the system's
/// switch, the words wrapping beside it at large text. With the calendar off for the app in iOS
/// Settings (`isRefused`), it says so under the switch, with a green button
/// that goes there, as `ReminderCard` does.
public struct CalendarCard: View {
    @Binding private var isOn: Bool
    private let isRefused: Bool
    private let openSettings: () -> Void

    public init(isOn: Binding<Bool>, isRefused: Bool, openSettings: @escaping () -> Void) {
        _isOn = isOn
        self.isRefused = isRefused
        self.openSettings = openSettings
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Toggle(isOn: $isOn) {
                Text("Add to Calendar")
                    .font(.ppRowTitle)
                    .foregroundStyle(.pp(.textPrimary))
            }
            .padding(ValueRowFill.inset)
            if isRefused {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    Text("Calendar access is off for PlusPlus.")
                        .font(.ppRowDetail)
                        .foregroundStyle(.pp(.textSecondary))
                        .fixedSize(horizontal: false, vertical: true)
                    Button(action: openSettings) {
                        HStack(spacing: Spacing.sm) {
                            Text("Enable in Settings")
                            Image(systemName: "arrow.up.forward")
                                .imageScale(.small)
                                .fontWeight(.semibold)
                                .accessibilityHidden(true)
                        }
                    }
                    .buttonStyle(.greenPill())
                    .accessibilityHint("Opens Settings")
                }
                .padding([.horizontal, .bottom], ValueRowFill.inset)
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .valueRowFill()
    }
}

#Preview {
    @Previewable @State var isOn = true
    VStack(spacing: Spacing.sm) {
        CalendarCard(isOn: $isOn, isRefused: false) { }
        CalendarCard(isOn: .constant(false), isRefused: true) { }
    }
    .padding(Spacing.md)
    .frame(maxHeight: .infinity)
    .sheetGround()
}
#endif
