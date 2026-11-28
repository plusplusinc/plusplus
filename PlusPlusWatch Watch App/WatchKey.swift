#if canImport(Session)
import DesignSystem
import SwiftUI

/// A key: a pill, cream for the one primary key, dark otherwise, with the share of a count run
/// filling it purple from its leading edge. Over the fill its word turns the cream key's dark,
/// switching where the fill's edge crosses it, as the phone's count key does
/// (`PrimaryKeyButtonStyle.countKey`). A new word fades in over the old as the key changes
/// (Pause to Continue), the pill staying.
struct WatchKey: View {
    let title: String
    var fill: Double?
    var isPrimary = false
    var isSmall = false
    /// A dark key whose word is red: Discard, beside Finish.
    var isDestructive = false
    let action: () -> Void
    /// As the page sets it from the screen's corners (`WatchPage.key(cornerRadius:)`).
    @Environment(\.watchKeyHeight) private var height

    init(
        _ title: LocalizedStringResource,
        fill: Double? = nil,
        isPrimary: Bool = false,
        isSmall: Bool = false,
        isDestructive: Bool = false,
        action: @escaping () -> Void,
    ) {
        self.title = String(localized: title)
        self.fill = fill
        self.isPrimary = isPrimary
        self.isSmall = isSmall
        self.isDestructive = isDestructive
        self.action = action
    }

    var body: some View {
        Button(role: isDestructive ? .destructive : nil, action: action) {
            KeyFace(
                title: title,
                fill: fill,
                isPrimary: isPrimary,
                isSmall: isSmall,
                isDestructive: isDestructive,
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .frame(height: height)
    }
}

/// A key's face (`WatchKey`), drawn to fill the frame it is given.
struct KeyFace: View {
    let title: String
    var fill: Double?
    var isPrimary = false
    var isSmall = false
    var isDestructive = false
    @Environment(\.isLuminanceReduced) private var isWristDown
    @Environment(\.forcesDim) private var forcesDim

    private var isDimmed: Bool {
        isWristDown || forcesDim
    }

    var body: some View {
        word(in: textColor)
            .overlay {
                if let fill, !isDimmed {
                    word(in: Color.pp(.onPrimaryKey))
                        .mask(alignment: .leading) { filled(fill) }
                        .accessibilityHidden(true)
                }
            }
            .background {
                if isDimmed {
                    // Wrist down: an outline, with no fill and no purple.
                    Capsule().strokeBorder(Color.pp(.borderStrong), lineWidth: 1.5)
                } else {
                    Capsule().fill(Color.pp(isPrimary ? .primaryKey : .surface))
                }
                if let fill, !isDimmed {
                    filled(fill)
                        .foregroundStyle(Color.pp(.done))
                        .clipShape(Capsule())
                }
            }
            .watchAnimation(WatchMotion.change, value: isPrimary)
    }

    /// The word, a new one fading in over the old on the key's change.
    private func word(in color: Color) -> some View {
        ZStack {
            Text(LocalizedStringKey(title))
                .ppWatchFont(isSmall ? .pairKey : .key)
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 8)
                .id(title)
                .transition(.opacity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .watchAnimation(WatchMotion.change, value: title)
    }

    /// The share `fill` of the key, from its leading edge.
    private func filled(_ fill: Double) -> some View {
        GeometryReader { proxy in
            Rectangle()
                .frame(width: proxy.size.width * fill)
                .animation(.linear(duration: 1), value: fill)
        }
    }

    private var textColor: Color {
        if isDimmed {
            return .pp(.textSecondary)
        }
        if isDestructive {
            return .red
        }
        return .pp(isPrimary ? .onPrimaryKey : .textPrimary)
    }
}
#endif
