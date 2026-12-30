import SwiftUI

/// A row of a Settings card that says something or leads somewhere, with no state of its own: its
/// name at a row title's size and, trailing, an optional value, quieter and in regular weight, its
/// numbers in SF Mono. With somewhere to go (`Destination`), the whole row is the button, a mark
/// at its trailing edge: a chevron for a screen of the app's, an arrow for what opens outside it,
/// which VoiceOver hears in the button's hint. Where the name and the value won't fit side by
/// side, the value goes under the name (`LineOrStack`), and an address too long for a line of its
/// own breaks after its @, never inside a word. VoiceOver reads the name and the value as one
/// element.
public struct InfoRow: View {
    private let title: AttributedString
    private let value: String?
    private let destination: Destination?

    /// Where a tap goes.
    public enum Destination {
        /// A screen of the app's own, pushed.
        case screen(open: () -> Void)
        /// Out of the app: what opens, as VoiceOver's hint says it, and what opens it.
        case outside(hint: String, open: () -> Void)

        var symbol: String {
            switch self {
            case .screen: "chevron.forward"
            case .outside: "arrow.up.forward"
            }
        }

        var hint: String {
            switch self {
            case .screen: ""
            case let .outside(hint, _): hint
            }
        }

        var open: () -> Void {
            switch self {
            case let .screen(open), let .outside(_, open): open
            }
        }
    }

    public init(_ title: String, value: String? = nil, destination: Destination? = nil) {
        self.init(AttributedString(title), value: value, destination: destination)
    }

    /// With runs of its own colors and fonts, as the numbers done after a workout.
    public init(
        _ title: AttributedString,
        value: String? = nil,
        destination: Destination? = nil,
    ) {
        self.title = title
        self.value = value
        self.destination = destination
    }

    public var body: some View {
        if let destination {
            Button(action: destination.open) { row }
                .buttonStyle(InfoRowStyle())
                .accessibilityHint(destination.hint)
        } else {
            row
                .accessibilityElement(children: .combine)
        }
    }

    private var row: some View {
        HStack(spacing: Spacing.sm) {
            if let value {
                LineOrStack(spacing: Spacing.xs) {
                    name
                    Text(AttributedString.monoNumbers(
                        Self.breakable(value),
                        font: .ppRowTitleNumber.weight(.regular),
                    ))
                    .font(.ppRowTitle.weight(.regular))
                    .foregroundStyle(.pp(.textSecondary))
                    .accessibilityLabel(value)
                }
            } else {
                name
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let destination {
                Image(systemName: destination.symbol)
                    .font(.ppRowTitle)
                    .imageScale(.small)
                    .foregroundStyle(.pp(.textSecondary))
                    .accessibilityHidden(true)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(.vertical, Spacing.sm + Spacing.xs)
        .frame(minHeight: Touch.minimum)
        .contentShape(.rect)
    }

    /// The value with a zero-width space after an @, the one place an address may break.
    private static func breakable(_ value: String) -> String {
        value.replacing("@", with: "@\u{200B}")
    }

    private var name: some View {
        Text(title)
            .font(.ppRowTitle)
            .foregroundStyle(.pp(.textPrimary))
    }
}

/// The row dims under a finger, as a key does (`keyPress(isPressed:)`).
private struct InfoRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .keyPress(isPressed: configuration.isPressed)
    }
}

#Preview {
    VStack(spacing: 0) {
        InfoRow("About", destination: .screen { })
        InfoRow("Privacy policy", destination: .outside(hint: "Opens in your browser") { })
        InfoRow(
            "Contact",
            value: "support@plusplus.fit",
            destination: .outside(hint: "Starts an email") { },
        )
        InfoRow("Version", value: "1.0.0 (640)")
    }
    .settingsCard()
    .padding(Spacing.md)
    .frame(maxHeight: .infinity)
    .sheetGround()
}
