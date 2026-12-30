import SwiftUI

/// A row of Log: a finished workout's name, and under it a gray line of `detail`'s parts
/// (`SpacedParts`), its numbers in SF Mono. VoiceOver reads the row as one element, `spoken`.
public struct LogRow: View {
    private let title: String
    private let detail: [String]
    private let spoken: String
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(_ title: String, detail: [String], spoken: String) {
        self.title = title
        self.detail = detail
        self.spoken = spoken
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(title)
                .font(.ppWorkoutName)
                .foregroundStyle(.pp(.textPrimary))
            Text(AttributedString.monoNumbers(
                SpacedParts.text(detail, stacked: dynamicTypeSize.isAccessibilitySize) ?? "",
                font: .ppRowDetailNumber,
            ))
            .font(.ppRowDetail)
            .foregroundStyle(.pp(.textSecondary))
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, Spacing.md)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }
}

#Preview {
    ScrollView {
        VStack(spacing: 0) {
            LogRow("Upper body", detail: ["Thu, Nov 19", "51 min"], spoken: "Upper body")
            LogRow("Legs and core", detail: ["Tue, Nov 17", "44 min"], spoken: "Legs and core")
        }
        .padding(.horizontal, Spacing.md)
    }
    .background(Color.pp(.background))
}
