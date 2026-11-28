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
                Button { tap(mainTap) } label: {
                    KeyFace(
                        title: title,
                        fill: fill,
                        isPrimary: isPrimary,
                        isSmall: isPair,
                        part: isPair ? .leading : .whole,
                    )
                    .contentShape(geometry.shape(isPair ? .leading : .whole))
                }
                .buttonStyle(.plain)
                .frame(width: isPair ? width - Self.gap - extend : width)
                .opacity(key == nil ? 0 : 1)
                .allowsHitTesting(key != nil)
                .accessibilityHidden(key == nil)
                Button { tap(.extendRest) } label: {
                    KeyFace(title: "+15", isSmall: true, part: .trailing)
                        .contentShape(geometry.shape(.trailing))
                }
                .buttonStyle(.plain)
                .frame(width: max(extend, 1))
                .opacity(isPair ? 1 : 0)
                .offset(x: width - extend)
                .allowsHitTesting(isPair)
                .accessibilityHidden(!isPair)
            }
            .watchAnimation(WatchMotion.change, value: shape)
        }
        .frame(height: geometry.height)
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
