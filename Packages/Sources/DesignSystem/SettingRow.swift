import SwiftUI

/// A setting on a rounded fill of its own: its name leading and, trailing, what it is set to, gray
/// when that is off. Tapping them opens, under them in the same fill, what changes it, and tapping
/// again closes it (`opensInPlace(_:)`). Where the name and the value won't fit side by side, the
/// value goes under the name (`LineOrStack`). What it opens to brings its own room at the sides
/// and the bottom: `Spacing.md` for words, `Spacing.sm` for a control as wide as the row. VoiceOver
/// reads one button: the name, then the value and whether it is open; closed, what it would open
/// to is out of its reach.
public struct SettingRow<Content: View>: View {
    private let title: String
    private let value: String
    private let isOff: Bool
    private let isOpen: Bool
    private let onToggle: () -> Void
    private let content: Content

    public init(
        _ title: String,
        value: String,
        isOff: Bool = false,
        isOpen: Bool,
        onToggle: @escaping () -> Void,
        @ViewBuilder content: () -> Content,
    ) {
        self.title = title
        self.value = value
        self.isOff = isOff
        self.isOpen = isOpen
        self.onToggle = onToggle
        self.content = content()
    }

    public var body: some View {
        VStack(spacing: 0) {
            header
            content
                .accessibilityShown(isOpen)
                .opensInPlace(isOpen)
        }
        .valueRowFill()
    }

    /// A tap, not a `Button`, whose label trails its fill as rows above it open (`ValueRow`).
    private var header: some View {
        LineOrStack(spacing: Spacing.xs) {
            Text(title)
                .foregroundStyle(.pp(.textPrimary))
            // One text whose words change, so a new value swaps in place.
            Text(AttributedString.monoNumbers(value, font: .ppRowTitleNumber))
                .foregroundStyle(.pp(isOff ? .textSecondary : .textPrimary))
        }
        .font(.ppRowTitle)
        .padding(ValueRowFill.inset)
        .geometryGroup()
        .contentShape(.rect)
        .onTapGesture(perform: onToggle)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        // SwiftUI has no trait or value of its own for a row that opens.
        .accessibilityValue(isOpen ? "\(value), expanded" : "\(value), collapsed")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onToggle() }
    }
}

/// What a setting the system owns opens to (`SettingRow`): a button as wide as the row that
/// changes it, neutral when the setting is on and green when it is off, the state with something
/// to do; an arrow after its words when it opens another app, where the setting lives, which
/// VoiceOver hears in the button's hint; and under it, then, a line in the caption style on where
/// to go there. With no button that can take the person there, the line alone.
public struct SettingChange: View {
    private let way: Way
    private let isOn: Bool

    /// The way to change the setting.
    public enum Way {
        /// A button: its words, the app it opens when it leaves this one, which VoiceOver hears
        /// in its hint in place of the arrow, the line under it, and what it does.
        case button(String, opens: String? = nil, note: String? = nil, action: () -> Void)
        /// No button can take the person there: only the line on where to go.
        case directions(String)
    }

    public init(_ way: Way, isOn: Bool) {
        self.way = way
        self.isOn = isOn
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            switch way {
            case let .button(title, opens, note, action):
                Button(action: action) {
                    HStack(spacing: Spacing.sm) {
                        Text(title)
                        if opens != nil {
                            Image(systemName: "arrow.up.forward")
                                .imageScale(.small)
                                .fontWeight(.semibold)
                                .accessibilityHidden(true)
                        }
                    }
                }
                .buttonStyle(isOn ? .pillOnSurface : .greenPill())
                // A hint, not the label: Voice Control finds a button by its visible words.
                .accessibilityHint(opens.map { "Opens \($0)" } ?? "")
                note.map(line)
            case let .directions(note):
                line(note)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding([.horizontal, .bottom], ValueRowFill.inset)
    }

    private func line(_ note: String) -> some View {
        Text(note)
            .font(.ppCaption)
            .foregroundStyle(.pp(.textSecondary))
            .fixedSize(horizontal: false, vertical: true)
    }
}

#Preview {
    @Previewable @State var open: Int? = 1
    let path = "Tap your picture, then Privacy › Apps › PlusPlus"
    VStack(spacing: Spacing.sm) {
        SettingRow("Apple Health", value: "Off", isOff: true, isOpen: open == 0) {
            withAnimation(.tapChange) { open = open == 0 ? nil : 0 }
        } content: {
            SettingChange(.button("Sync to Apple Health") { }, isOn: false)
        }
        SettingRow("Apple Health", value: "On", isOpen: open == 1) {
            withAnimation(.tapChange) { open = open == 1 ? nil : 1 }
        } content: {
            SettingChange(
                .button("Manage in Apple Health", opens: "Apple Health", note: path) { },
                isOn: true,
            )
        }
    }
    .padding(Spacing.md)
    .frame(maxHeight: .infinity)
    .sheetGround()
}
