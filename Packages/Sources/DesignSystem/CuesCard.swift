import SwiftUI

/// An exercise's cues at the top of its sheet: the person's own words on how to do it, written
/// once and shown on the exercise in every workout.
///
/// A `WordsCard`, labeled "Cues". The words start under the label whether they are one word or a
/// list, so nothing moves from beside the label to under it as they grow. They are plain body text
/// in the secondary gray, their line breaks and empty lines as written. With none, the card is one
/// row, with "Add". A tap anywhere on it opens the
/// cues for writing in a page of their own (`CuesPage`), pushed in the exercise's sheet.
public struct CuesCard: View {
    private let text: String
    private let onTap: () -> Void

    static let label = "Cues"
    static let add = "Add"
    /// The cues and their "Add", and the placeholder in `CuesPage`, in the regular gray: the
    /// tertiary gray read at 3.0:1 in Light (2026-12-23).
    static let ink = ColorToken.textSecondary

    public init(text: String, onTap: @escaping () -> Void) {
        self.text = text
        self.onTap = onTap
    }

    public var body: some View {
        WordsCard(
            label: Self.label,
            value: text.isEmpty ? Self.add : nil,
            spokenValue: text.isEmpty ? Self.add : text,
            onTap: onTap,
            words: text.isEmpty ? nil : words,
        )
    }

    private var words: some View {
        Text(verbatim: text)
            .font(.ppNote)
            .foregroundStyle(.pp(Self.ink))
    }
}

#Preview {
    VStack(alignment: .leading, spacing: Spacing.sm) {
        CuesCard(text: "") { }
        CuesCard(text: "Slow") { }
        CuesCard(text: "Seat on 4, elbows tucked\nPause two seconds at the bottom") { }
    }
    .padding(Spacing.md)
    .frame(maxHeight: .infinity, alignment: .top)
    .background(Color.pp(.background))
}
