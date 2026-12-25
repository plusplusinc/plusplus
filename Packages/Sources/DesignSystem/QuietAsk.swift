import SwiftUI

/// A question on a screen's ground, no card, that is easy to leave alone: its sentence leading, in
/// the secondary text color, then a gray pill that says yes and an × that says no
/// (`DismissMark`). At accessibility sizes the pill and × go under the sentence, which takes the
/// whole width. Quieter than `PromptRow`, whose green asks for a tap, and like it swapped for a
/// `PromptNote` with `promptSwap(isNote:reduceMotion:)`.
public struct QuietAsk: View {
    private let question: String
    private let yes: String
    private let take: () -> Void
    private let dismiss: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(
        _ question: String,
        yes: String,
        take: @escaping () -> Void,
        dismiss: @escaping () -> Void,
    ) {
        self.question = question
        self.yes = yes
        self.take = take
        self.dismiss = dismiss
    }

    public var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(HStackLayout(spacing: Spacing.sm))
        layout {
            Text(question)
                .font(.ppRowDetail)
                .foregroundStyle(.pp(.textSecondary))
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: Spacing.xs) {
                Button(yes, action: take)
                    .buttonStyle(.pill)
                DismissMark(action: dismiss)
            }
            .fixedSize()
        }
        .frame(minHeight: PromptRow.height)
    }
}

#Preview {
    QuietAsk("Share usage data to help improve PlusPlus?", yes: "Share", take: { }, dismiss: { })
        .padding(Spacing.md)
        .background(Color.pp(.background))
}
