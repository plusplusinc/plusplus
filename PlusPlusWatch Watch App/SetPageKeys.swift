import DesignSystem
import SwiftUI
import WorkoutStore

/// The set page's key, which changes shape rather than swapping: one key keeps its place
/// through every key, its word and fill changing inside it; through a rest it narrows to Skip as
/// +15 grows out beside it, the two splitting the one key's outline (`WatchKeyPart`), and back.
/// Through "Start in" it is gone, its room kept.
struct SetPageKeys: View {
    let key: WatchFace.Key?
    let tap: (SetPageTap) -> Void
    @Environment(\.watchKey) private var geometry

    /// Between Skip and +15.
    private static let gap: CGFloat = 5
    /// +15's share of the row beside Skip.
    private static let extendShare: CGFloat = 0.45

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let extend = isPair ? (width - Self.gap) * Self.extendShare : 0
            ZStack(alignment: .leading) {
                let main = KeyFace(
                    title: title,
                    fill: fill,
                    isPrimary: isPrimary,
                    isSmall: isPair,
                    part: isPair ? .leading : .whole,
                )
                .contentShape(geometry.shape(isPair ? .leading : .whole))
                Self.button(main, shown: key != nil, label: spoken) { tap(mainTap) }
                    .frame(width: isPair ? width - Self.gap - extend : width)
                    .opacity(key == nil ? 0 : 1)
                    .allowsHitTesting(key != nil)
                let extendFace = KeyFace(title: "+15", isSmall: true, part: .trailing)
                    .contentShape(geometry.shape(.trailing))
                // The phone's words for its +15 s key (`CountKeys`).
                Self.button(
                    extendFace,
                    shown: isPair,
                    label: String(localized: "Plus 15 seconds"),
                ) { tap(.extendRest) }
                    .frame(width: max(extend, 1))
                    .opacity(isPair ? 1 : 0)
                    .offset(x: width - extend)
                    .allowsHitTesting(isPair)
            }
            .watchAnimation(WatchMotion.change, value: shape)
        }
        .frame(height: geometry.height)
    }

    /// A key while `shown`; else its face, hidden, kept for the move. A Button faded out stayed in
    /// the accessibility tree whatever `accessibilityHidden` said, so "+15" was there on a set
    /// and an empty key through "Start in". `label` is what VoiceOver reads for the key in place
    /// of its face's words, on the key alone: on the hidden face it would be an element of its
    /// own.
    @ViewBuilder
    private static func button(
        _ face: some View,
        shown: Bool,
        label: String,
        action: @escaping () -> Void,
    ) -> some View {
        if shown {
            Button(action: action) { face }.buttonStyle(.plain).accessibilityLabel(label)
        } else {
            // Out of the tree whole: `hidden()`, as the key is faded out here anyway.
            face.hidden()
        }
    }

    /// The row's shape, which its keys move between: one key, Skip and +15, or none.
    private enum Shape: Equatable {
        case one
        case pair
        case none
    }

    private var shape: Shape {
        switch key {
        case .rest: .pair
        case nil: .none
        default: .one
        }
    }

    private var isPair: Bool {
        shape == .pair
    }

    private var title: String {
        switch key {
        case let .log(text): text
        case .finish: String(localized: "Finish")
        case .resume: String(localized: "Continue")
        case .logEarly: String(localized: "Log early")
        case .rest: String(localized: "Skip")
        case nil: ""
        }
    }

    /// The key as VoiceOver says it, whole as the phone's is (`WorkoutScreen.spokenKey`), as the
    /// page says what a short word means only to someone looking at it.
    private var spoken: String {
        switch key {
        case .finish: String(localized: "Finish workout")
        case .resume: String(localized: "Continue workout")
        case .rest: String(localized: "Skip rest")
        case .log, .logEarly, nil: title
        }
    }

    private var fill: Double? {
        switch key {
        case let .rest(fill), let .logEarly(fill): fill
        default: nil
        }
    }

    private var isPrimary: Bool {
        switch key {
        case .log, .finish, .resume: true
        default: false
        }
    }

    private var mainTap: SetPageTap {
        switch key {
        case .finish: .finish
        case .resume: .resume
        case .logEarly: .logEarly
        case .rest: .skipRest
        case .log, nil: .log
        }
    }
}
