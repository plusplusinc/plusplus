#if os(iOS)
import SwiftUI

/// Whether the workouts coming are kept in Calendar: one row, "Calendar sync" and the system's
/// switch, the words wrapping beside it at large text; and under it, what there is to say
/// (`Detail`): a gray button that opens the calendar they are in, or, with the calendar off for
/// the app in iOS Settings or not saved, a line that says so and a green button to put it right,
/// as `ReminderCard` has.
public struct CalendarCard: View {
    @Binding private var isOn: Bool
    private let detail: Detail?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// What shows under the switch, and what its button does.
    public enum Detail {
        /// The workouts are in the calendar: its name, and the calendar symbol in its color.
        case saved(name: String, color: Color.Resolved, open: () -> Void)
        case failed(tryAgain: () -> Void)
        case refused(openSettings: () -> Void)
    }

    /// `detail` is nil while there is nothing to say.
    public init(isOn: Binding<Bool>, detail: Detail?) {
        _isOn = isOn
        self.detail = detail
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Toggle(isOn: $isOn) {
                Text("Calendar sync")
                    .font(.ppRowTitle)
                    .foregroundStyle(.pp(.textPrimary))
            }
            .padding(ValueRowFill.inset)
            switch detail {
            case let .saved(name, color, open):
                Button(action: open) {
                    calendarLabel {
                        Image(systemName: "calendar")
                            .foregroundStyle(ReadableTint(color: color))
                            .accessibilityHidden(true)
                        HStack(spacing: Spacing.sm) {
                            Text(name)
                            leavingArrow
                        }
                    }
                }
                .buttonStyle(.pillOnSurface)
                .accessibilityHint("Opens Calendar")
                .padding([.horizontal, .bottom], ValueRowFill.inset)
                .transition(.opacity)
            case let .failed(tryAgain):
                problem("Couldn't save to Calendar.") {
                    Button("Try again", action: tryAgain)
                }
            case let .refused(openSettings):
                problem("Calendar access is off for PlusPlus.") {
                    Button(action: openSettings) {
                        HStack(spacing: Spacing.sm) {
                            Text("Enable in Settings")
                            leavingArrow
                        }
                    }
                    .accessibilityHint("Opens Settings")
                }
            case nil: EmptyView()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .valueRowFill()
    }

    /// The symbol beside the name, and over it at the accessibility sizes, where beside it even
    /// "PlusPlus" broke in two.
    private var calendarLabel: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Spacing.xs))
            : AnyLayout(HStackLayout(spacing: Spacing.sm))
    }

    /// After the words of a button that opens another app.
    private var leavingArrow: some View {
        Image(systemName: "arrow.up.forward")
            .imageScale(.small)
            .fontWeight(.semibold)
            .accessibilityHidden(true)
    }

    private func problem(_ words: LocalizedStringKey, button: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text(words)
                .font(.ppRowDetail)
                .foregroundStyle(.pp(.textSecondary))
                .fixedSize(horizontal: false, vertical: true)
            button()
                .buttonStyle(.greenPill())
        }
        .padding([.horizontal, .bottom], ValueRowFill.inset)
        .transition(.opacity)
    }
}

/// A color the person chose elsewhere, on a gray pill (`pillOnSurface`): itself where it stands
/// at least 3:1 from the pill, as a mark must, in the look it is drawn in, and the pill's
/// label's color where it doesn't.
nonisolated struct ReadableTint: ShapeStyle {
    let color: Color.Resolved

    func resolve(in environment: EnvironmentValues) -> Color.Resolved {
        let pill = Color.pp(.pillOnSurface).resolve(in: environment)
        return contrast(RGB(color), RGB(pill)) >= 3
            ? color
            : Color.pp(.textPrimary).resolve(in: environment)
    }
}

nonisolated extension RGB {
    fileprivate init(_ color: Color.Resolved) {
        self.init(
            red: Double(color.red),
            green: Double(color.green),
            blue: Double(color.blue),
        )
    }
}

#Preview {
    @Previewable @State var isOn = true
    VStack(spacing: Spacing.sm) {
        CalendarCard(
            isOn: $isOn,
            detail: isOn ? .saved(
                name: "PlusPlus",
                color: Color.Resolved(red: 0, green: 0.8, blue: 0.4),
            ) { } : nil,
        )
        CalendarCard(isOn: .constant(true), detail: .failed { })
        CalendarCard(isOn: .constant(false), detail: .refused { })
    }
    .padding(Spacing.md)
    .frame(maxHeight: .infinity)
    .sheetGround()
}
#endif
