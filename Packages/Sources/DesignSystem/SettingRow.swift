import SwiftUI

/// A setting on a rounded fill of its own: its name leading and, trailing, what it is set to, gray
/// when that is off. Tapping them opens, under them in the same fill, what changes it, and tapping
/// again closes it (`opensInPlace(_:)`). Where the name and the value won't fit side by side, the
/// value goes under the name (`LineOrStack`). What it opens to brings its own room at the sides
/// and the bottom: `Spacing.md` for words, `Spacing.sm` for a control as wide as the row. VoiceOver
/// reads one button: the name, then the value and whether it is open; closed, what it would open
/// to is out of its reach. One that turns on and off (`isOn`) has the system's switch in its
/// value's place while it is open, a second element to VoiceOver. Off, what it opens to stays as
/// it is, dimmed (`dimmedWhileOff(_:)`), so the switch moves nothing. Where that sets a number, as
/// a reminder's time (`dial`), it reads beside the switch, dimmed with the rest, its digits rolling
/// by the way it went as a `ValueRow`'s do, and while it is on, VoiceOver steps it by swiping up
/// and down on the row (`onStep`).
public struct SettingRow<Content: View>: View {
    private let title: String
    private let value: String
    private let dial: (text: String, number: Double)?
    private let isOff: Bool
    private let isOn: Binding<Bool>?
    private let isOpen: Bool
    private let onToggle: () -> Void
    private let onStep: ((StepKey) -> Void)?
    private let content: Content
    /// The switch's, with the room to a value beside it.
    @State private var switchWidth: CGFloat = 0
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// `value` is what it is set to, and `dial`, whether on or off, what it is or would be on.
    public init(
        _ title: String,
        value: String,
        dial: (text: String, number: Double)? = nil,
        isOff: Bool = false,
        isOn: Binding<Bool>? = nil,
        isOpen: Bool,
        onToggle: @escaping () -> Void,
        onStep: ((StepKey) -> Void)? = nil,
        @ViewBuilder content: () -> Content,
    ) {
        self.title = title
        self.value = value
        self.dial = dial
        self.isOff = isOff
        self.isOn = isOn
        self.isOpen = isOpen
        self.onToggle = onToggle
        self.onStep = onStep
        self.content = content()
    }

    public var body: some View {
        VStack(spacing: 0) {
            header
                // Over the header, whose one element would take it in. At the accessibility sizes
                // it stands on the value's line, which can be under the name.
                .overlay(
                    alignment: dynamicTypeSize.isAccessibilitySize ? .bottomTrailing : .trailing,
                ) {
                    isOn.map(toggle)
                }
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
            // A text for each value, so they swap by their trailing edges: in one text whose words
            // change, a long one going slid out past the row's.
            ZStack(alignment: .trailing) {
                if let dial, isOpen || !isOff {
                    Group {
                        if dial.text.first?.isNumber == true {
                            // One text at the accessibility sizes, which wrap it: apart from its
                            // number, "min before" wrapped in a column beside it.
                            if dynamicTypeSize.isAccessibilitySize {
                                ValueText(text: dial.text, number: dial.number)
                            } else {
                                RulerValue(value: RowValue(dial.text), number: dial.number)
                            }
                        } else {
                            Text(dial.text)
                                .foregroundStyle(.pp(.textPrimary))
                        }
                    }
                    .transition(.opacity)
                    .dimmedWhileOff(isOff)
                } else {
                    Text(AttributedString.monoNumbers(value, font: .ppRowTitleNumber))
                        .foregroundStyle(.pp(isOff ? .textSecondary : .textPrimary))
                        .id(value)
                        .transition(.opacity)
                }
            }
            .opacity(isOpen && isOn != nil && dial == nil ? 0 : 1)
            .padding(.trailing, isOpen && isOn != nil && dial != nil ? switchWidth : 0)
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
        .adjusts(onStep.map { step in
            { key in
                guard !isOff else { return }
                withAnimation(.quickChange) { step(key) }
            }
        })
    }

    private func toggle(_ isOn: Binding<Bool>) -> some View {
        Toggle(title, isOn: isOn)
            .labelsHidden()
            .onGeometryChange(for: CGFloat.self, of: \.size.width) {
                switchWidth = $0 + Spacing.sm
            }
            .opacity(isOpen ? 1 : 0)
            .allowsHitTesting(isOpen)
            .accessibilityShown(isOpen)
            .padding(.horizontal, ValueRowFill.inset)
            .padding(.vertical, dynamicTypeSize.isAccessibilitySize ? ValueRowFill.inset : 0)
            .transition(.opacity)
    }
}

extension View {
    /// VoiceOver's swipe up and down, `step`'s; without it, the view isn't read as adjustable. A
    /// row
    /// has one or not for good: the branch is another view.
    @ViewBuilder
    fileprivate func adjusts(_ step: ((StepKey) -> Void)?) -> some View {
        if let step {
            accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: step(.increase)
                case .decrement: step(.decrease)
                @unknown default: break
                }
            }
        } else {
            self
        }
    }

    /// What a setting opens to while its switch is off (`SettingRow`): in place, a third as strong,
    /// and out of reach, which VoiceOver reads as dimmed.
    func dimmedWhileOff(_ isOff: Bool) -> some View {
        opacity(isOff ? 1 / 3 : 1)
            .disabled(isOff)
            .allowsHitTesting(!isOff)
    }
}

/// What a setting that can't do its work opens to (`SettingRow`): a line that says why, and a
/// green button to put it right, with an arrow after its words when it opens another app, which
/// VoiceOver hears in the button's hint.
struct SettingProblem: View {
    private let problem: LocalizedStringKey
    private let button: LocalizedStringKey
    private let opens: String?
    private let action: () -> Void

    init(
        _ problem: LocalizedStringKey,
        button: LocalizedStringKey,
        opens: String? = nil,
        action: @escaping () -> Void,
    ) {
        self.problem = problem
        self.button = button
        self.opens = opens
        self.action = action
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text(problem)
                .font(.ppRowDetail)
                .foregroundStyle(.pp(.textSecondary))
                .fixedSize(horizontal: false, vertical: true)
            Button(action: action) {
                HStack(spacing: Spacing.sm) {
                    Text(button)
                    if opens != nil {
                        LeavingArrow()
                    }
                }
            }
            .buttonStyle(.greenPill())
            .accessibilityHint(opens.map { "Opens \($0)" } ?? "")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding([.horizontal, .bottom], ValueRowFill.inset)
    }
}

/// After the words of a button that opens another app.
struct LeavingArrow: View {
    var body: some View {
        Image(systemName: "arrow.up.forward")
            .imageScale(.small)
            .fontWeight(.semibold)
            .accessibilityHidden(true)
    }
}

/// The label of a button led by a symbol in a color of its own: the symbol beside the words, and
/// over them at the accessibility sizes, where beside it they broke mid-word. `leaves` puts the
/// arrow after them.
struct SymbolLabel<Tint: ShapeStyle>: View {
    let symbol: String?
    let tint: Tint
    let title: String
    let leaves: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Spacing.xs))
            : AnyLayout(HStackLayout(spacing: Spacing.sm))
        layout {
            if let symbol {
                Image(systemName: symbol)
                    .foregroundStyle(tint)
                    .accessibilityHidden(true)
            }
            HStack(spacing: Spacing.sm) {
                Text(title)
                if leaves {
                    LeavingArrow()
                }
            }
        }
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
        /// in its hint in place of the arrow, the line under it, and what it does. A symbol
        /// leads the words in green on the neutral button, which without it reads as disabled.
        case button(
            String,
            symbol: String? = nil,
            opens: String? = nil,
            note: String? = nil,
            action: () -> Void,
        )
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
            case let .button(title, symbol, opens, note, action):
                Button(action: action) {
                    SymbolLabel(
                        symbol: isOn ? symbol : nil,
                        tint: .pp(.accent),
                        title: title,
                        leaves: opens != nil,
                    )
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
                .button(
                    "Manage in Apple Health",
                    symbol: "heart.fill",
                    opens: "Apple Health",
                    note: path,
                ) { },
                isOn: true,
            )
        }
    }
    .padding(Spacing.md)
    .frame(maxHeight: .infinity)
    .sheetGround()
}
