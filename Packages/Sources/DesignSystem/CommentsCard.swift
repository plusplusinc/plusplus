import SwiftUI

/// A comment as it is drawn: when it was written, as text, and its words.
public struct WrittenComment: Identifiable, Equatable {
    public let id: UUID
    let when: String
    let words: String

    public init(id: UUID, when: String, words: String) {
        self.id = id
        self.when = when
        self.words = words
    }
}

/// A comment: when, small and secondary, over its words in primary body text, their lines as
/// written, both from the leading edge. VoiceOver reads it as one, when first.
struct CommentWords: View {
    let comment: WrittenComment

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(verbatim: comment.when)
                .font(.ppRowDetail)
                .foregroundStyle(.pp(.textSecondary))
            Text(verbatim: comment.words)
                .font(.ppNote)
                .foregroundStyle(.pp(.textPrimary))
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// An exercise's comments in its sheet, under its cues: with none, the cues' own row, "Comments"
/// and "Add"; with some, how many, where "Add" was, and the newest whole under the label. A tap
/// anywhere on it opens them all, in a page of their own (`CommentsPage`).
public struct CommentsCard: View {
    private let count: Int?
    private let newest: WrittenComment?
    private let onTap: () -> Void
    @Environment(\.locale) private var locale

    static let label = "Comments"

    /// `count` is nil until they are read, for the moment that can take: the label
    /// alone, so "Add" never shows on an exercise that has some.
    public init(count: Int?, newest: WrittenComment?, onTap: @escaping () -> Void) {
        self.count = count
        self.newest = newest
        self.onTap = onTap
    }

    public var body: some View {
        let value = count.map {
            $0 == 0 ? CuesCard.add : $0.formatted(.number.locale(locale))
        }
        WordsCard(
            label: Self.label,
            value: value,
            spacing: Spacing.sm,
            // "2, Dec 24, Felt easy at 25".
            spokenValue: [value, newest?.when, newest?.words].compactMap(\.self)
                .joined(separator: ", "),
            onTap: onTap,
            words: newest.map(CommentWords.init),
        )
    }
}

#Preview {
    VStack(spacing: Spacing.sm) {
        CommentsCard(count: 0, newest: nil) { }
        CommentsCard(
            count: 1,
            newest: WrittenComment(
                id: UUID(),
                when: "Dec 24",
                words: "Left shoulder pinched on the last set, so I dropped to 20 and it went away",
            ),
        ) { }
    }
    .padding(Spacing.md)
    .frame(maxHeight: .infinity, alignment: .top)
    .background(Color.pp(.background))
}
