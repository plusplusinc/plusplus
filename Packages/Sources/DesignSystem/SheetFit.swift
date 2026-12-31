#if os(iOS)
import SwiftUI

/// The height a sheet stands at to fit its content, and the one it left for it.
public struct SheetFit: Equatable {
    /// Inside the sheet's safe area, as a `.height` detent measures; nil until measured, and the
    /// sheet at the system's medium.
    public private(set) var height: CGFloat?
    fileprivate private(set) var left: CGFloat?

    public init() { }

    /// Goes to `height`, unless it is there already, within the fraction of a point a scroll view
    /// rests on.
    public mutating func move(to height: CGFloat) {
        if let current = self.height, abs(current - height) <= 1 { return }
        left = self.height
        self.height = height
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
        modifier(FittedSheet(shown: fit.height ?? 0, fit: fit))
    }
}

/// The height a fitted sheet asks for, for a test, where no system sheet shows to take it.
struct FittedHeight: PreferenceKey {
    static let defaultValue: CGFloat? = nil

    static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) {
        value = value ?? nextValue()
    }
}

/// The height as drawn, which the animation runs from the old one to the new one. Until it is
/// there the old one is a detent too: at no detent as it set off, the sheet jumped to its new
/// height in one frame, ahead of its rows. Then the new one is alone, so a drag has one height
/// to rest at.
private struct FittedSheet: ViewModifier, Animatable {
    var shown: CGFloat
    let fit: SheetFit

    var animatableData: CGFloat {
        get { shown }
        set { shown = newValue }
    }

    func body(content: Content) -> some View {
        content.presentationDetents(detents, selection: .constant(detent(fit.height)))
            .preference(key: FittedHeight.self, value: fit.height)
    }

    private var detents: Set<PresentationDetent> {
        guard let left = fit.left, shown != fit.height else { return [detent(fit.height)] }
        return [detent(left), detent(fit.height)]
    }

    private func detent(_ height: CGFloat?) -> PresentationDetent {
        height.map { .height($0) } ?? .medium
    }
}
#endif
