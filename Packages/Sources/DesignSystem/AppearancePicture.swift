import SwiftUI

/// One of the three things Appearance is set to, as iOS's Display & Brightness draws its own two:
/// a tiny phone of the workout screen in that look (`TinyPhone`), drawn in it whatever the app is
/// in, its name under it. Automatic's is Light on its leading half and Dark on its trailing one.
/// The chosen phone is outlined in the page's active color (`accent`), which crossfades on
/// `.tapChange`. `isVoid` draws what is dark in Void's colors, so the picture shows what the
/// person will get. VoiceOver reads one button: the name, selected when chosen, and what
/// Automatic does as its hint.
struct AppearancePicture: View {
    let choice: AppearanceChoice
    let isChosen: Bool
    let isVoid: Bool
    let action: () -> Void

    init(
        _ choice: AppearanceChoice,
        isChosen: Bool,
        isVoid: Bool,
        action: @escaping () -> Void,
    ) {
        self.choice = choice
        self.isChosen = isChosen
        self.isVoid = isVoid
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: Spacing.sm) {
                TinyPhone(choice, isVoid: isVoid, isOutlined: isChosen)
                Text(choice.name)
                    .font(.ppRowDetail)
                    .foregroundStyle(.pp(.textPrimary))
            }
            .animation(.tapChange, value: isChosen)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(choice.name)
        .accessibilityHint(choice == .automatic ? "Follows your phone's light or dark" : "")
        .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
    }
}

/// A small picture of the workout screen, in `choice`'s look whatever the page's: a
/// phone-shaped rounded rectangle in `background` with a `separator` edge, so it shows on any
/// card; inside, from the top, the current exercise's dot in the active color (`accent`), a bar
/// for its name (`textPrimary`), its three set bars, one done (`done`) and two to come
/// (`toDo`), and at the bottom the key at the foot of the screen (`accent`). Around it, room for
/// an outline in the page's active color, shown when `isOutlined`, its corner the phone's
/// opened by that room at every size. A picture: no text, hidden from VoiceOver. Every length
/// is a multiple of the phone's width, which grows with Dynamic Type up to the largest size
/// short of the accessibility sizes (`largest`), as a list's icons stop growing. Smart Invert
/// leaves it as drawn: inverted, the light phone was dark and the dark one light.
struct TinyPhone: View {
    static let largest = DynamicTypeSize.xxxLarge

    let choice: AppearanceChoice
    let isVoid: Bool
    let isOutlined: Bool

    init(_ choice: AppearanceChoice, isVoid: Bool, isOutlined: Bool) {
        self.choice = choice
        self.isVoid = isVoid
        self.isOutlined = isOutlined
    }

    var body: some View {
        Picture(choice: choice, isVoid: isVoid, isOutlined: isOutlined)
            .dynamicTypeSize(...Self.largest)
    }
}

/// `TinyPhone`, at the text size around it.
private struct Picture: View {
    let choice: AppearanceChoice
    let isVoid: Bool
    let isOutlined: Bool

    /// Three across a card on a 375-point phone at the largest size it grows to, with room
    /// between.
    @ScaledMetric(relativeTo: .body) private var width: CGFloat = 62

    /// Points at a width of 44; `scale` turns them into this width's.
    private enum Base {
        static let width: CGFloat = 44
        static let height: CGFloat = 72
        static let corner: CGFloat = 9
        static let inset: CGFloat = 7
        static let gap: CGFloat = 5
        static let dot: CGFloat = 7
        static let nameWidth: CGFloat = 22
        static let nameHeight: CGFloat = 3
        static let setHeight: CGFloat = 2
        static let setGap: CGFloat = 2
        static let keyHeight: CGFloat = 10
        static let edge: CGFloat = 1
    }

    /// Thick enough to read in the active color on a card as dark as the phone.
    private static let outline: CGFloat = 2
    /// Between the outline and the phone.
    private static let outlineGap: CGFloat = 3

    private var scale: CGFloat {
        width / Base.width
    }

    var body: some View {
        let corner = Base.corner * scale
        let room = Self.outline + Self.outlineGap
        ZStack {
            switch choice {
            case .light: phone(.light, corner: corner)
            case .dark: phone(.dark, corner: corner)
            case .automatic:
                // A point past the middle, under the dark half: ending where that starts, both
                // soft on a fraction of a pixel, the card showed between them.
                phone(.light, corner: corner)
                    .mask(alignment: .leading) { Rectangle().frame(width: width / 2 + 1) }
                phone(.dark, corner: corner)
                    .mask(alignment: .trailing) { Rectangle().frame(width: width / 2) }
            }
        }
        .accessibilityIgnoresInvertColors()
        .padding(room)
        .overlay {
            RoundedRectangle(cornerRadius: corner + room, style: .continuous)
                .strokeBorder(.pp(.accent), lineWidth: Self.outline)
                .opacity(isOutlined ? 1 : 0)
        }
        .accessibilityHidden(true)
    }

    private func phone(_ appearance: Appearance, corner: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        return VStack(alignment: .leading, spacing: Base.gap * scale) {
            Circle()
                .fill(.pp(.accent))
                .frame(width: Base.dot * scale, height: Base.dot * scale)
            Capsule()
                .fill(.pp(.textPrimary))
                .frame(width: Base.nameWidth * scale, height: Base.nameHeight * scale)
            HStack(spacing: Base.setGap * scale) {
                setBar(.done)
                setBar(.toDo)
                setBar(.toDo)
            }
            Spacer(minLength: 0)
            Capsule()
                .fill(.pp(.accent))
                .frame(height: Base.keyHeight * scale)
        }
        .padding(Base.inset * scale)
        .frame(width: width, height: Base.height * scale, alignment: .topLeading)
        .background(shape.fill(.pp(.background)))
        .overlay(shape.strokeBorder(.pp(.separator), lineWidth: Base.edge))
        .environment(\.colorScheme, appearance.colorScheme)
        .environment(\.isVoid, isVoid)
        // A picture of the workout screen, so in its screen's look on a sheet too.
        .environment(\.isOnSheet, false)
    }

    private func setBar(_ token: ColorToken) -> some View {
        Capsule()
            .fill(.pp(token))
            .frame(maxWidth: .infinity)
            .frame(height: Base.setHeight * scale)
    }
}

#Preview {
    HStack(spacing: Spacing.xl) {
        AppearancePicture(.automatic, isChosen: false, isVoid: true) { }
        AppearancePicture(.light, isChosen: false, isVoid: true) { }
        AppearancePicture(.dark, isChosen: true, isVoid: true) { }
    }
    .padding(Spacing.md)
    .background(Color.pp(.surface))
}
