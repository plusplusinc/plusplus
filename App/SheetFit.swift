import DesignSystem
import SwiftUI

/// The height a sheet stands at to fit its content, and the one it left for it.
struct SheetFit: Equatable {
    /// Inside the sheet's safe area, as a `.height` detent measures; nil until measured, and the
    /// sheet at the system's medium.
    private(set) var height: CGFloat?
    private(set) var left: CGFloat?

    /// Goes to `height`, unless it is there already, within the fraction of a point a scroll view
    /// rests on.
    mutating func move(to height: CGFloat) {
        if let current = self.height, abs(current - height) <= 1 { return }
        left = self.height
        self.height = height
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
/// that opens or closes in it, and scrolls only where the screen is too short for it:
/// to its end as `needsEnd` turns true, when something to act on has come in there.
///
/// One whose changes wait to be confirmed (`confirming`) has the app's checkmark at the top right,
/// which keeps them and closes, and is disabled while nothing differs from what the sheet opened
/// with. Close drops them. A drag down doesn't close the sheet while there are any: where changes
/// are kept as they are made, it means done.
///
/// While its content shows a page of its own, pushed over it (`showsPage`), the sheet goes to
/// large with the keyboard or a drag, as the exercise's own sheet does, and grows to the system's
/// medium once the page calls `fitPage`, as its push ends: grown with the push, the page's foot
/// rode up with the sheet, then dropped. Back from it, it fits its content again.
struct FittingSheet<Content: View>: View {
    let title: String
    /// Smaller, under the title.
    var subtitle: String?
    var needsEnd = false
    var confirming: Confirming?
    var showsPage = false
    @ViewBuilder let content: Content

    struct Confirming {
        let isChanged: Bool
        let keep: () -> Void
    }

    @State private var fitted = SheetFit()
    /// The height that fits its content, whether or not a page is over it.
    @State private var contentHeight: CGFloat?
    /// The system's medium, inside the safe area: the sheet's height before it is first fitted.
    @State private var medium: CGFloat?
    /// Dragged to large, with a page over its content.
    @State private var isLarge = false
    @State private var position = ScrollPosition()
    @State private var room = SheetRoom()
    /// `needsEnd` has turned true, and the sheet hasn't come to its new height: scrolled to before
    /// then, the end is where it was.
    @State private var owesEnd = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        NavigationStack {
            ScrollView {
                content
                    .padding([.horizontal, .top], Spacing.md)
                    .padding(.bottom, room.isAboveIndicator ? 0 : Spacing.md)
            }
            .scrollPosition($position)
            .onChange(of: needsEnd) { owesEnd = needsEnd }
            .scrollBounceBehavior(.basedOnSize)
            .onScrollGeometryChange(for: CGFloat?.self, of: fittingHeight) { _, height in
                contentHeight = height ?? contentHeight
                if !showsPage {
                    fit(height)
                }
            }
            .onChange(of: showsPage) {
                isLarge = false
                if !showsPage {
                    fit(contentHeight)
                }
            }
            .headerGround()
            .background(Color.pp(.background))
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // As the exercise's own sheet has its name (`ExerciseSheet`).
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 0) {
                        BalancedText(
                            title,
                            lineLimit: subtitle == nil ? 2 : 1,
                            maxWidth: room.title,
                        )
                        .font(.ppBarTitle)
                        if let subtitle {
                            Text(subtitle)
                                .font(.ppCaption)
                                .foregroundStyle(.pp(.textSecondary))
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityShowsLargeContentViewer()
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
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
        .environment(\.fitPage, SheetExpansion {
            fit([contentHeight, medium].compactMap(\.self).max())
        })
        .interactiveDismissDisabled(confirming?.isChanged == true)
        .onGeometryChange(for: SheetRoom.self, of: SheetRoom.init) { room = $0 }
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { medium = medium ?? $0 }
        .modifier(FittedSheet(
            shown: fitted.height ?? 0,
            fit: fitted,
            isLarge: showsPage ? $isLarge : nil,
        ))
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

    /// Takes the sheet to `height`: at once the first time, before it has risen far, and with
    /// Reduce Motion, as its rows open; else in the motion of the row that opened or closed. The
    /// content's size is the open row's from the first frame of its animation, so the sheet moves
    /// with it.
    private func fit(_ height: CGFloat?) {
        guard let height else { return }
        withAnimation(fitted.height == nil || reduceMotion ? nil : .tapChange) {
            fitted.move(to: height)
        } completion: {
            guard owesEnd else { return }
            owesEnd = false
            withAnimation(reduceMotion ? nil : .tapChange) {
                position.scrollTo(edge: .bottom)
            }
        }
    }
}

extension EnvironmentValues {
    /// Grows a `FittingSheet` for the page pushed over its content; nil in a sheet that needn't.
    @Entry var fitPage: SheetExpansion?
}

/// The height as drawn, which the animation runs from the old one to the new one. Until it is
/// there the old one is a detent too: at no detent as it set off, the sheet jumped to its new
/// height in one frame, ahead of its rows. Then the new one is alone, so a drag has one height
/// to rest at, and large besides where it may go there (`isLarge`).
private struct FittedSheet: ViewModifier, Animatable {
    var shown: CGFloat
    let fit: SheetFit
    /// Whether it is at large; nil where it can't be.
    let isLarge: Binding<Bool>?

    var animatableData: CGFloat {
        get { shown }
        set { shown = newValue }
    }

    func body(content: Content) -> some View {
        content.presentationDetents(detents, selection: Binding {
            isLarge?.wrappedValue == true ? .large : detent(fit.height)
        } set: {
            isLarge?.wrappedValue = $0 == .large
        })
    }

    private var detents: Set<PresentationDetent> {
        var detents: Set = [detent(fit.height)]
        if let left = fit.left, shown != fit.height {
            detents.insert(detent(left))
        }
        if isLarge != nil {
            detents.insert(.large)
        }
        return detents
    }

    private func detent(_ height: CGFloat?) -> PresentationDetent {
        height.map { .height($0) } ?? .medium
    }
}
