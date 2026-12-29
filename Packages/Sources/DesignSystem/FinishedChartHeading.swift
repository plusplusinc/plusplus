import SwiftUI

/// What is over a `FinishedChart`: over its axis, a heart, for what the numbers there count; with a
/// finger on the line, whose part that is on and the heart rate there; and where there turned out
/// to
/// be no line, that. It is one height whichever it says.
struct FinishedChartHeading: View {
    struct Read {
        let name: String
        let beats: String
    }

    let read: Read?
    let note: String?
    let hasTrace: Bool

    var body: some View {
        ZStack(alignment: .leading) {
            // Unseen, for its height.
            Text(verbatim: "0").font(.ppRowTitle).hidden()
            if let read {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    // A name too long is a little smaller rather than cut.
                    Text(read.name)
                        .font(.ppRowTitle)
                        .minimumScaleFactor(0.75)
                    Spacer(minLength: 0)
                    Text(AttributedString.monoNumbers(read.beats, font: .ppRowDetailNumber))
                        .font(.ppRowDetail)
                        .layoutPriority(1)
                }
                // At once, to keep up with the finger.
                .transition(.identity)
            } else if let note {
                Text(note)
                    .font(.ppRowDetail)
                    .foregroundStyle(.pp(.textSecondary))
                    .transition(.opacity)
            } else if hasTrace {
                Image(systemName: "heart.fill")
                    .font(.ppCaption)
                    .foregroundStyle(.pp(.textSecondary))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .transition(.opacity)
            }
        }
        .foregroundStyle(.pp(.textPrimary))
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .transaction(value: read == nil) { $0.animation = nil }
        .animation(.fade, value: note)
    }
}
