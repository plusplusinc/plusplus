import SwiftUI

/// The rounded fill a sheet's row sits on (`ValueRow`, `SettingRow`), and the inset of everything
/// in it; the cues above an exercise's rows (`CuesCard`) sit on the same, so they read as one
/// stack.
enum ValueRowFill {
    static let inset = Spacing.md
    /// The controls' own inset, at which a key's corners are concentric with the fill's.
    static let controlInset = Spacing.sm
    /// The height of the − and + keys where one pair stands alone.
    static let keyHeight: CGFloat = 60
    static let cornerRadius = controlInset + Radius.key
}

extension View {
    /// Puts the view on a `ValueRow`'s fill.
    func valueRowFill() -> some View {
        background(Color.pp(.surface), in: .rect(cornerRadius: ValueRowFill.cornerRadius))
    }

    /// What a row holds under its header, always laid out: only as much of it shows as its height
    /// allows, so nothing draws past the row's edges, and it fades, held to its top, as the row
    /// opens and closes. It is at its own height even while closed, so nothing in it, and no gap
    /// measured from it, changes as it opens. What is in it leaves VoiceOver by
    /// `accessibilityShown(_:)`.
    func opensInPlace(_ isOpen: Bool) -> some View {
        fixedSize(horizontal: false, vertical: true)
            .opacity(isOpen ? 1 : 0)
            .allowsHitTesting(isOpen)
            .frame(maxWidth: .infinity)
            .frame(height: isOpen ? nil : 0, alignment: .top)
            .clipped()
    }
}

/// A row's note under its fill: inset to the label, in a grouped list's footer type, and shown
/// only while the row is open.
struct ValueRowFooter<Content: View>: View {
    let isShown: Bool
    let inset: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        content
            .font(.ppRowDetail)
            .foregroundStyle(.pp(.textSecondary))
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, inset)
            .padding(.vertical, Spacing.sm)
            .opacity(isShown ? 1 : 0)
            .accessibilityShown(isShown)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: isShown ? nil : 0, alignment: .top)
            .clipped()
    }
}
