import SwiftUI

/// What a finished workout's title says under its name, the day it was, in a purple pill where the
/// workout screen has its own. It opens nothing, and VoiceOver reads it as text.
public struct FinishedDay: View {
    private let day: String
    private let spoken: String

    public init(day: String, spoken: String) {
        self.day = day
        self.spoken = spoken
    }

    public var body: some View {
        Text(day)
            .font(.ppRowDetail.weight(.semibold))
            .lineLimit(1)
            .foregroundStyle(.pp(.background))
            .padding(.horizontal, Spacing.md - Spacing.xs)
            .padding(.vertical, Spacing.xs + Spacing.xxs)
            .background(.pp(.done), in: .capsule)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)
    }
}

#Preview {
    FinishedDay(day: "Thu, Dec 24", spoken: "")
        .padding()
        .background(Color.pp(.background))
}
