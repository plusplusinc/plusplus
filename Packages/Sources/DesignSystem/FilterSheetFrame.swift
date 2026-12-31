#if os(iOS)
import SwiftUI

/// What every filter's sheet is, `ChipSheet`'s, `LengthSheet`'s, and `LevelSheet`'s: a header with
/// the title, read as a heading, and a round glass × (`GlassCloseButton`, Add exercise's own
/// Close, read "Done" since nothing it closes is undone), fixed at the top; under it the content,
/// from the top. Content that fits stays still under a drag; content that doesn't scrolls under
/// the header.
///
/// The sheet opens at half height (decided 2026-11-23), empty room under the content, so
/// nothing sits near the bottom of the screen. Where the content doesn't fit in that, as at the
/// largest text sizes, the sheet also offers full height. Level's is instead as tall as its
/// content (`fitsContent`, decided 2026-12-31), so more of the list shows as its slider is
/// dragged; it scrolls only where the screen is too short for it.
///
/// Where the title and the × won't fit side by side, the × goes under the title (`LineOrStack`),
/// which beside it broke mid-word.
///
/// The sheet is the screen's own color (`background`), as the exercise sheet and Add exercise
/// are: an unchosen chip's `pill` stands 1.29:1 from it, and 1.14 to 1.17:1 from `surface`. In
/// Void `sheetGround()` lifts it to a gray over the black screen.
struct FilterSheetFrame<Content: View>: View {
    let title: String
    let fitsContent: Bool
    let onDone: () -> Void
    let content: Content

    @State private var detent = PresentationDetent.medium
    @State private var overflow = SheetOverflow()
    @State private var fit = SheetFit()
    /// The header's height and the content's, which the fitted sheet is as tall as; nil until
    /// measured.
    @State private var headerHeight: CGFloat?
    @State private var contentHeight: CGFloat?
    /// The home indicator's room is under a fitted sheet's content, and all it needs there.
    @State private var isAboveIndicator = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        title: String,
        fitsContent: Bool = false,
        onDone: @escaping () -> Void,
        @ViewBuilder content: () -> Content,
    ) {
        self.title = title
        self.fitsContent = fitsContent
        self.onDone = onDone
        self.content = content()
    }

    var body: some View {
        if fitsContent {
            sheet
                .onGeometryChange(for: Bool.self) { $0.safeAreaInsets.bottom > 0 } action: {
                    isAboveIndicator = $0
                }
                .sheetFits(fit)
        } else {
            sheet
                .presentationDetents(
                    overflow.offersLarge ? [.medium, .large] : [.medium],
                    selection: $detent,
                )
        }
    }

    private var sheet: some View {
        VStack(spacing: 0) {
            header
                .padding([.horizontal, .top], Spacing.md)
                .onGeometryChange(for: CGFloat.self, of: \.size.height) {
                    headerHeight = $0
                    fitContent()
                }
            ScrollView {
                content
                    .padding(.horizontal, Spacing.md)
                    .padding(.top, Spacing.sm)
                    .padding(.bottom, fitsContent && isAboveIndicator ? 0 : Spacing.md)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .onScrollGeometryChange(for: SheetOverflow.Reading.self) { geometry in
                SheetOverflow.Reading(
                    content: geometry.contentSize.height,
                    room: geometry.containerSize.height,
                )
            } action: { _, reading in
                overflow.read(reading, atMedium: detent == .medium)
                contentHeight = reading.content
                fitContent()
            }
            .scrollBounceBehavior(.basedOnSize)
            .fadesUnderHeader()
        }
        .presentationDragIndicator(.visible)
        .sheetGround()
    }

    private func fitContent() {
        guard fitsContent, let headerHeight, let contentHeight else { return }
        withAnimation(fit.motion(reduceMotion: reduceMotion)) {
            fit.move(to: headerHeight + contentHeight)
        }
    }

    private var header: some View {
        LineOrStack(spacing: 0) {
            Text(title)
                .font(.ppBarTitle)
                .foregroundStyle(Color.pp(.textPrimary))
                .accessibilityAddTraits(.isHeader)
            GlassCloseButton("Done", action: onDone)
                // The size Add exercise's Close reaches, which the bar stops growing; uncapped,
                // at the largest sizes it stood 120 pt and pushed under the title.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
    }
}
#endif
