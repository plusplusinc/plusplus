import DesignSystem
import SwiftUI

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
/// with. Close asks before it drops them (`question`). A drag down doesn't close the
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
            withAnimation(fitted.motion(reduceMotion: reduceMotion)) { fitted.fill(isFull) }
        })
        .sheetFits(fitted)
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
        withAnimation(fitted.motion(reduceMotion: reduceMotion)) {
            fitted.move(to: height)
        }
    }
}
