import SwiftUI

/// The heading over a finished workout's exercises: how many, a gray note after it, "all as
/// planned", and trailing, small and gray, what the rows' own trailing words are of, "Since last
/// time". Where they don't fit on one line the last goes under.
public struct ExercisesHeading: View {
    private let title: String
    private let note: String?
    private let trailing: String?

    public init(_ title: String, note: String? = nil, trailing: String? = nil) {
        self.title = title
        self.note = note
        self.trailing = trailing
    }

    public var body: some View {
        LineOrStack(spacing: Spacing.xs) {
            Text("\(Text(title).font(.ppPrimaryKey))\(gray)")
                .foregroundStyle(.pp(.textPrimary))
                .accessibilityAddTraits(.isHeader)
            Text(trailing ?? "")
                .font(.ppCaption)
                .foregroundStyle(.pp(.textSecondary))
                .accessibilityHidden(trailing == nil)
        }
    }

    private var gray: Text {
        Text(note.map { ", \($0)" } ?? "")
            .font(.ppRowDetail)
            .foregroundStyle(.pp(.textSecondary))
    }
}

#Preview {
    VStack(spacing: Spacing.lg) {
        ExercisesHeading("3 exercises", trailing: "Since last time")
        ExercisesHeading("3 exercises", note: "all as planned", trailing: "Since last time")
    }
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
