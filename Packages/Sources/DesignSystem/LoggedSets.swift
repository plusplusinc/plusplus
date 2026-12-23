import SwiftUI

/// At the accessibility sizes, where the sets' bars go unlabeled, the current exercise's logged
/// sets listed under its figures, one to a line, in order: each set's numbers in full, "5×45", in
/// SF Mono and `done` purple, as `SetLine` labels a logged set, with chevrons where a tap opens
/// it. A tap opens the set's own sheet, as a tap on its label does at the other sizes
/// (`setTargets()`), and VoiceOver reads each as its own button there, "Set 1, logged, 5 reps, 45
/// pounds" (as drawn and picked 2026-12-23). Only logged sets take a line, so no blank room sits
/// under the figures: the list grows by a line as a set is logged, on the log's own transaction,
/// the line fading in as what is below moves down for it (decided 2026-12-23).
struct LoggedSets: View {
    let marks: [SetMark]

    @Environment(\.captionInPlace) private var captionInPlace

    var body: some View {
        // While the list crossfades, the sets as the screen has them now, in both copies, as
        // the line's labels do (`CaptionInPlace`).
        let marks = captionInPlace?.focus.sets ?? marks
        VStack(alignment: .leading, spacing: Spacing.xs) {
            // By the set's index, which `.set(index)` opens, so a line keeps its identity.
            ForEach(logged(marks), id: \.offset) { index, mark in
                HStack(alignment: .center, spacing: Spacing.sm) {
                    Text(AttributedString.monoNumbers(mark.full, font: .ppCurrentProgress))
                        .font(.ppCurrentProgress)
                        .foregroundStyle(.pp(SetLine.color(of: .logged)))
                        .lineLimit(1)
                        .minimumScaleFactor(Self.leastScale)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.ppCurrentProgress.weight(.semibold))
                        .foregroundStyle(.pp(.rail))
                        .opacity(mark.opens ? 1 : 0)
                        .accessibilityHidden(true)
                }
                .setTarget(mark.opens ? .set(index) : nil, spoken: mark.spoken)
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // With none logged, it takes back the gap its row keeps over it, so nothing blank sits
        // under the figures; the first log brings it in with its line.
        .topSpace(marks.contains { $0.state == .logged } ? 0 : -Self.gapOver)
    }

    /// The logged sets, each with its index among all the sets.
    private func logged(_ marks: [SetMark]) -> [(offset: Int, element: SetMark)] {
        marks.enumerated().filter { $0.element.state == .logged }
    }

    /// The gap the row keeps over the list, between it and the figures (`RowLabel`).
    static let gapOver = Spacing.lg

    /// The least a set's numbers shrink to, so a long one, "12×102.5", still shows whole.
    static let leastScale: CGFloat = 0.5
}

#Preview {
    LoggedSets(marks: [
        SetMark(full: "5×45", short: "5", state: .logged, opens: true),
        SetMark(full: "4×45", short: "4", state: .logged, opens: true),
        SetMark(full: "5×45", short: "5", state: .current, opens: true),
    ])
    .padding()
    .background(Color.pp(.background))
    .dynamicTypeSize(.accessibility5)
}
