#if os(iOS)
import SwiftUI

/// The height a sheet stands at to fit its content, and the one it left for it.
public struct SheetFit: Equatable {
    /// Inside the sheet's safe area, as a `.height` detent measures; nil until measured, and the
    /// sheet at the system's medium.
    public private(set) var height: CGFloat?
    /// At full height for a page pushed in it, whatever its content's, until the page is gone.
    private var isFull = false
    fileprivate private(set) var left: PresentationDetent?
    /// How many times it has moved, which an animated move runs up to.
    fileprivate private(set) var moves: CGFloat = 0

    public init() { }

    /// Goes to `height`, unless it is there already, within the fraction of a point a scroll view
    /// rests on.
    public mutating func move(to height: CGFloat) {
        if let current = self.height, abs(current - height) <= 1 { return }
        let left = self.height == nil ? nil : detent
        self.height = height
        guard !isFull else { return }
        moved(from: left)
    }

    /// Goes to full height, or back to its content's.
    public mutating func fill(_ isFull: Bool) {
        guard isFull != self.isFull else { return }
        let left = detent
        self.isFull = isFull
        moved(from: left)
    }

    private mutating func moved(from left: PresentationDetent?) {
        self.left = left
        moves += 1
    }

    fileprivate var detent: PresentationDetent {
        isFull ? .large : height.map { .height($0) } ?? .medium
    }

    /// What to move in: nothing the first time, before the sheet has risen far, nor with Reduce
    /// Motion; else the motion of the row that opened or closed in the sheet.
    public func motion(reduceMotion: Bool) -> Animation? {
        height == nil || reduceMotion ? nil : .tapChange
    }
}

extension View {
    /// Holds the sheet this view is in at `fit`'s height, its only one; the system holds one
    /// taller than the screen to the screen.
    public func sheetFits(_ fit: SheetFit) -> some View {
        modifier(FittedSheet(moved: fit.moves, fit: fit))
    }
}

/// The height a fitted sheet asks for, for a test, where no system sheet shows to take it.
struct FittedHeight: FirstValueKey {
    typealias Wrapped = CGFloat
}

/// The room a fitted sheet leaves under its content. Where the Home indicator's is there, that is
/// all it needs: more on top of it read as a gap under the last card, three times the one beside
/// it.
public nonisolated struct SheetBottomRoom: Equatable {
    private var isAboveIndicator = true

    public init() { }

    public init(_ sheet: GeometryProxy) {
        isAboveIndicator = sheet.safeAreaInsets.bottom > 0
    }

    public var padding: CGFloat {
        isAboveIndicator ? 0 : Spacing.md
    }
}

/// The move as drawn, which the animation runs to its end. Until it is there the old height is a
/// detent too: at no detent as it set off, the sheet jumped to its new height in one frame, ahead
/// of its rows. Then the new one is alone, so a drag has one height to rest at.
private struct FittedSheet: ViewModifier, Animatable {
    var moved: CGFloat
    let fit: SheetFit

    var animatableData: CGFloat {
        get { moved }
        set { moved = newValue }
    }

    func body(content: Content) -> some View {
        content.presentationDetents(detents, selection: .constant(fit.detent))
            .preference(key: FittedHeight.self, value: fit.height)
    }

    private var detents: Set<PresentationDetent> {
        guard let left = fit.left, moved != fit.moves else { return [fit.detent] }
        return [left, fit.detent]
    }
}
#endif
