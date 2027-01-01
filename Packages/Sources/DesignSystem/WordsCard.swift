import SwiftUI

/// A card for the person's own words among an exercise's value rows (`CuesCard`, `CommentsCard`):
/// on the rows' fill and inset, labeled as they are. The words start on the line under the label
/// and take the card's whole width. Its `value`, as "Add" with none written, goes where a row's
/// value does: trailing, or under the label at the accessibility sizes. A tap anywhere opens it.
struct WordsCard<Words: View>: View {
    let label: String
    let value: String?
    /// Between the label and the words.
    var spacing = Spacing.xxs
    let spokenValue: String
    let onTap: () -> Void
    /// Pass an optional view as a value (`x.map { … }`), so a card with none has no room for it.
    let words: Words?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: spacing) {
                header
                if let words {
                    words
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(ValueRowFill.inset)
            .valueRowFill()
            .contentShape(.rect(cornerRadius: ValueRowFill.cornerRadius))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(spokenValue)
    }

    private var header: some View {
        let isRow = !dynamicTypeSize.isAccessibilitySize
        let layout = isRow
            ? AnyLayout(HStackLayout(spacing: Spacing.sm))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
        return layout {
            Text(label)
                .font(.ppRowTitle)
                .foregroundStyle(.pp(.textPrimary))
            if let value {
                if isRow {
                    Spacer()
                }
                Text(verbatim: value)
                    .font(.ppNote)
                    .foregroundStyle(.pp(CuesCard.ink))
            }
        }
    }
}
