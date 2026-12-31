#if os(iOS)
import SwiftUI

/// What Settings' Calendar sync row opens to, under the switch in its header: what there is to say
/// (`Detail`), nothing while there is nothing.
public struct CalendarOptions: View {
    private let detail: Detail?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// What shows, and what its button does.
    public enum Detail {
        /// The next workout as its event, and a gray button that opens its calendar, its name and
        /// the calendar symbol in its color; dimmed in place while they aren't in it
        /// (`dimmedWhileOff(_:)`). No button without `open`.
        case workouts(
            next: EventPicture,
            calendar: String,
            color: Color.Resolved,
            areSaved: Bool,
            open: (() -> Void)?,
        )
        /// They couldn't be saved: a line that says so, and a green button to try again.
        case failed(tryAgain: () -> Void)
        /// Calendar is off for the app in iOS Settings: the same, to go there.
        case refused(openSettings: () -> Void)
    }

    public init(_ detail: Detail?) {
        self.detail = detail
    }

    public var body: some View {
        VStack(spacing: 0) {
            switch detail {
            case let .workouts(next, calendar, color, areSaved, open):
                VStack(spacing: Spacing.sm) {
                    next.padding(.horizontal, ValueRowFill.controlInset)
                    open.map {
                        link(to: calendar, color: color, open: $0)
                            .accessibilityRemoveTraits(areSaved ? [] : .isButton)
                    }
                }
                .dimmedWhileOff(!areSaved)
                .padding(
                    .bottom,
                    open == nil ? ValueRowFill.controlInset : ValueRowFill.inset,
                )
                .transition(.opacity)
            case let .failed(tryAgain):
                SettingProblem(
                    "Couldn't save to Calendar.",
                    button: "Try again",
                    action: tryAgain,
                )
                .transition(.opacity)
            case let .refused(openSettings):
                SettingProblem(
                    "Calendar access is off for PlusPlus.",
                    button: "Enable in Settings",
                    opens: "Settings",
                    action: openSettings,
                )
                .transition(.opacity)
            case nil: EmptyView()
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func link(
        to calendar: String,
        color: Color.Resolved,
        open: @escaping () -> Void,
    ) -> some View {
        Button(action: open) {
            linkLabel {
                Image(systemName: "calendar")
                    .foregroundStyle(ReadableTint(color: color, on: .pillOnSurface, by: 3))
                    .accessibilityHidden(true)
                HStack(spacing: Spacing.sm) {
                    Text(calendar)
                    LeavingArrow()
                }
            }
        }
        .buttonStyle(.pillOnSurface)
        .accessibilityHint("Opens Calendar")
        .padding(.horizontal, ValueRowFill.inset)
    }

    /// The symbol beside the name, and over it at the accessibility sizes, where beside it even
    /// "PlusPlus" broke in two.
    private var linkLabel: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Spacing.xs))
            : AnyLayout(HStackLayout(spacing: Spacing.sm))
    }
}

/// A color the person chose elsewhere, on `ground`: itself where it stands `ratio` from it in the
/// look it is drawn in, 3:1 for a mark and 4.5:1 for words, and the primary text's where it
/// doesn't. `tinted` is how much of the color the ground itself has over it.
nonisolated struct ReadableTint: ShapeStyle {
    let color: Color.Resolved
    let ground: ColorToken
    let tinted: Double
    let ratio: Double

    init(color: Color.Resolved, on ground: ColorToken, tinted: Double = 0, by ratio: Double) {
        self.color = color
        self.ground = ground
        self.tinted = tinted
        self.ratio = ratio
    }

    func resolve(in environment: EnvironmentValues) -> Color.Resolved {
        let under = Color.pp(ground).resolve(in: environment)
        func drawn(_ part: KeyPath<Color.Resolved, Float>) -> Double {
            Double(under[keyPath: part])
                + Double(color[keyPath: part] - under[keyPath: part]) * tinted
        }
        let tint = RGB(red: drawn(\.red), green: drawn(\.green), blue: drawn(\.blue))
        return contrast(RGB(color), tint) >= ratio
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
    let start = Date(timeIntervalSinceReferenceDate: 820_404_000)
    let green = Color.Resolved(red: 0, green: 0.8, blue: 0.4)
    VStack(spacing: Spacing.sm) {
        SettingRow(
            "Calendar sync",
            value: isOn ? "On" : "Off",
            isOff: !isOn,
            isOn: $isOn.animation(.tapChange),
            isOpen: true,
        ) { } content: {
            CalendarOptions(.workouts(
                next: EventPicture(
                    name: "Don\u{2019}t feel like an old man yet",
                    start: start,
                    end: start.addingTimeInterval(30 * 60),
                    color: green,
                ),
                calendar: "PlusPlus",
                color: green,
                areSaved: isOn,
            ) { })
        }
        SettingRow("Calendar sync", value: "On", isOn: .constant(true), isOpen: true) { } content: {
            CalendarOptions(.failed { })
        }
        SettingRow("Calendar sync", value: "Off", isOff: true, isOpen: true) { } content: {
            CalendarOptions(.refused { })
        }
    }
    .padding(Spacing.md)
    .frame(maxHeight: .infinity)
    .sheetGround()
}
#endif
