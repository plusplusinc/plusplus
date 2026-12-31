import SwiftUI

/// What Settings' Appearance row opens to: Automatic, Light, and Dark, a picture of each side by
/// side (`AppearancePicture`), or one over another at the accessibility sizes, where a third of
/// the row is too narrow for "Automatic"; then, past a separator, the Void switch, which draws the
/// pictures' dark in its colors. Void's row shows only where it can do something
/// (`Look.offersVoid`):
/// it fades as Light is chosen, in the motion of the change.
public struct AppearanceOptions: View {
    private let chosen: AppearanceChoice
    private let isVoid: Binding<Bool>
    private let offersVoid: Bool
    private let choose: (AppearanceChoice) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(
        chosen: AppearanceChoice,
        isVoid: Binding<Bool>,
        offersVoid: Bool,
        choose: @escaping (AppearanceChoice) -> Void,
    ) {
        self.chosen = chosen
        self.isVoid = isVoid
        self.offersVoid = offersVoid
        self.choose = choose
    }

    public var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Spacing.md))
            : AnyLayout(HStackLayout(spacing: 0))
        VStack(spacing: 0) {
            layout {
                ForEach(AppearanceChoice.allCases, id: \.self) { choice in
                    AppearancePicture(
                        choice,
                        isChosen: choice == chosen,
                        isVoid: isVoid.wrappedValue,
                    ) {
                        choose(choice)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, Spacing.md)
            .sensoryFeedback(.picked, trigger: chosen)
            if offersVoid {
                VStack(spacing: 0) {
                    CardSeparator()
                    VoidSwitch(isOn: isVoid)
                }
                .transition(.opacity)
            }
        }
        .padding(.horizontal, ValueRowFill.inset)
    }
}

/// Void's name at a row title's size, the system's switch trailing; at the accessibility sizes,
/// the switch under the name. What it does is its hint.
private struct VoidSwitch: View {
    @Binding var isOn: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    name
                        .accessibilityHidden(true)
                    Toggle(isOn: $isOn) { name }
                        .labelsHidden()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Toggle(isOn: $isOn) { name }
            }
        }
        .accessibilityHint("True black whenever the app is dark")
        .padding(.vertical, Spacing.sm + Spacing.xs)
    }

    private var name: some View {
        Text("Void")
            .font(.ppRowTitle)
            .foregroundStyle(.pp(.textPrimary))
            .fixedSize(horizontal: false, vertical: true)
    }
}

#Preview {
    @Previewable @State var chosen = AppearanceChoice.dark
    @Previewable @State var isVoid = false
    SettingRow("Appearance", value: chosen.name, isOpen: true) { } content: {
        AppearanceOptions(chosen: chosen, isVoid: $isVoid, offersVoid: chosen != .light) { choice in
            withAnimation(.tapChange) { chosen = choice }
        }
    }
    .padding(Spacing.md)
    .frame(maxHeight: .infinity)
    .sheetGround()
}
