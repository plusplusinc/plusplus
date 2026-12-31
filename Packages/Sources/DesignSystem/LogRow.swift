import SwiftUI

/// A row of Log: a finished workout's name, and under it a gray line of `detail`'s parts
/// (`SpacedParts`), its numbers in SF Mono. For a workout done today (`isToday`), the line's first
/// part, "Today", is semibold in the name's color. VoiceOver reads the row as one element,
/// `spoken`.
public struct LogRow: View {
    private let title: String
    private let detail: [String]
    private let isToday: Bool
    private let spoken: String
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(_ title: String, detail: [String], isToday: Bool = false, spoken: String) {
        self.title = title
        self.detail = detail
        self.isToday = isToday
        self.spoken = spoken
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(title)
                .font(.ppWorkoutName)
                .foregroundStyle(.pp(.textPrimary))
            Text(line)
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

    private var line: AttributedString {
        var line = AttributedString.monoNumbers(
            SpacedParts.text(detail, stacked: dynamicTypeSize.isAccessibilitySize) ?? "",
            font: .ppRowDetailNumber,
        )
        if isToday, let day = detail.first {
            let end = line.index(line.startIndex, offsetByCharacters: day.count)
            line[line.startIndex ..< end].font = .ppRowDetail.weight(.semibold)
            line[line.startIndex ..< end].foregroundColor = .pp(.textPrimary)
        }
        return line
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
