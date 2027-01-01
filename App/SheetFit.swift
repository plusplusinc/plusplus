import DesignSystem
import SwiftUI

/// The height a sheet stands at to fit its content, and the one it left for it.
struct SheetFit: Equatable {
    /// Inside the sheet's safe area, as a `.height` detent measures; nil until measured, and the
    /// sheet at the system's medium.
    private(set) var height: CGFloat?
    /// At full height for a page pushed in it, whatever its content's, until the page is gone.
    private(set) var isFull = false
    private(set) var left: PresentationDetent?
    /// How many times it has moved, which an animated move runs up to.
    private(set) var moves: CGFloat = 0

    /// Goes to `height`, unless it is there already, within the fraction of a point a scroll view
    /// rests on.
    mutating func move(to height: CGFloat) {
        if let current = self.height, abs(current - height) <= 1 { return }
        let left = self.height == nil ? nil : detent
        self.height = height
        guard !isFull else { return }
        moved(from: left)
    }

    /// Goes to full height, or back to its content's.
    mutating func fill(_ isFull: Bool) {
        guard isFull != self.isFull else { return }
        let left = detent
        self.isFull = isFull
        moved(from: left)
    }

    private mutating func moved(from left: PresentationDetent?) {
        self.left = left
        moves += 1
    }

    var detent: PresentationDetent {
        isFull ? .large : height.map { .height($0) } ?? .medium
    }
}

/// The room a sheet leaves around its content and its title.
private nonisolated struct SheetRoom: Equatable {
    /// The Home indicator's room is under the content: all it needs there, as more on top of that
    /// read as a gap under its last card, three times the one beside it.
    var isAboveIndicator = true
    /// The widest a title goes and is still centered in the sheet, with a button on one side
    /// alone: wider, the bar centers it in what the button leaves. Nil until measured.
    var title: CGFloat?

    init() { }

    init(_ sheet: GeometryProxy) {
        isAboveIndicator = sheet.safeAreaInsets.bottom > 0
        title = max(0, sheet.size.width - 2 * (Spacing.md + Touch.minimum + Spacing.md))
    }
}

/// A sheet as tall as what it holds, with an inline title, a long one on two lines, the system's
/// Close, and the drag indicator. It grows and shrinks with its content, in the motion of the row
/// that opens or closes in it, and scrolls only where the screen is too short for it. It is at full
/// height while a page its content pushes is up (`SheetFill`).
///
/// One whose changes wait to be confirmed (`confirming`) has the app's checkmark at the top right,
/// which keeps them and closes, and is disabled while nothing differs from what the sheet opened
/// with. Close asks before it drops them (`question`), as Cues does. A drag down doesn't close the
/// sheet while there are any: where changes are kept as they are made, it means done.
struct FittingSheet<Content: View>: View {
    let title: String
    var confirming: Confirming?
    @ViewBuilder let content: Content

    struct Confirming {
        let isChanged: Bool
        /// What Close asks while there are changes, "Discard changes to this set?".
        let question: LocalizedStringKey
        let keep: () -> Void
    }

    @State private var fitted = SheetFit()
    @State private var room = SheetRoom()
    @State private var asksToDiscard = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        NavigationStack {
            ScrollView {
                content
                    .padding([.horizontal, .top], Spacing.md)
                    .padding(.bottom, room.isAboveIndicator ? 0 : Spacing.md)
            }
            .scrollBounceBehavior(.basedOnSize)
            .onScrollGeometryChange(for: CGFloat?.self, of: fittingHeight) { _, height in
                fit(height)
            }
            .headerGround()
            .background(Color.pp(.background))
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // As the exercise's own sheet has its name (`ExerciseSheet`).
                ToolbarItem(placement: .principal) {
                    BalancedText(title, lineLimit: 2, maxWidth: room.title)
                        .font(.ppBarTitle)
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityShowsLargeContentViewer()
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) {
                        if confirming?.isChanged == true {
                            asksToDiscard = true
                        } else {
                            dismiss()
                        }
                    }
                }
                if let confirming {
                    ToolbarItem(placement: .confirmationAction) {
                        SaveButton {
                            confirming.keep()
                            dismiss()
                        }
                        .disabled(!confirming.isChanged)
                        .accessibilityIdentifier("fittingSheet.save")
                    }
                }
            }
        }
        .alert(confirming?.question ?? "", isPresented: $asksToDiscard) {
            Button("Discard changes", role: .destructive) { dismiss() }
            Button("Keep editing", role: .cancel) { }
        }
        .interactiveDismissDisabled(confirming?.isChanged == true)
        .onGeometryChange(for: SheetRoom.self, of: SheetRoom.init) { room = $0 }
        .environment(\.fillSheet, SheetFill { isFull in
            withAnimation(motion) { fitted.fill(isFull) }
        })
        .modifier(FittedSheet(moved: fitted.moves, fit: fitted))
        .presentationDragIndicator(.visible)
        .sheetGround()
    }

    /// The height inside the sheet's safe area that fits its content: the bar's, which insets the
    /// scroll view, and the content's. Nothing here is the sheet's own height, which differs
    /// from its scroll view's for a layout pass as it changes, and fitted by the two it went to
    /// a height neither asked for. Nil before the scroll view has its room.
    private func fittingHeight(_ geometry: ScrollGeometry) -> CGFloat? {
        guard geometry.containerSize.height > 0 else { return nil }
        return geometry.contentSize.height + geometry.contentInsets.top
    }

    /// Takes the sheet to `height`. The content's size is the open row's from the first frame of
    /// its animation, so the sheet moves with it.
    private func fit(_ height: CGFloat?) {
        guard let height else { return }
        withAnimation(motion) {
            fitted.move(to: height)
        }
    }

    /// Nothing the first time, before the sheet has risen far, nor with Reduce Motion, as its rows
    /// open; else the motion of the row that opened or closed.
    private var motion: Animation? {
        fitted.height == nil || reduceMotion ? nil : .tapChange
    }
}

/// The move as drawn, which the animation runs to its end. Until it is there the old height is a
/// detent too: at no detent as it set off, the sheet jumped to its new
/// height in one frame, ahead of its rows. Then the new one is alone, so a drag has one height
/// to rest at.
private struct FittedSheet: ViewModifier, Animatable {
    var moved: CGFloat
    let fit: SheetFit

    var animatableData: CGFloat {
        get { moved }
        set { moved = newValue }
    }

    func body(content: Content) -> some View {
        content.presentationDetents(detents, selection: .constant(fit.detent))
    }

    private var detents: Set<PresentationDetent> {
        guard let left = fit.left, moved != fit.moves else { return [fit.detent] }
        return [left, fit.detent]
    }
}
