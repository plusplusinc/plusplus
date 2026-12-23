import SwiftUI

/// At the accessibility sizes, where the sets' bars go unlabeled, the current exercise's logged
/// sets listed under its figures, one to a line, in order: each set's numbers in full, "5×45", in
/// SF Mono and `done` purple, as `SetLine` labels a logged set, with chevrons where a tap opens
/// it. A tap opens the set's own sheet, as a tap on its label does at the other sizes
/// (`setTargets()`), and VoiceOver reads each as its own button there, "Set 1, logged, 5 reps, 45
/// pounds" (as drawn and picked 2026-12-23). Every set keeps its line, unseen until it is logged,
/// so the
/// exercise stands one height through its sets and nothing below moves as one is logged: the
/// set's line fades in on the log's own transaction.
struct LoggedSets: View {
    let marks: [SetMark]

    @Environment(\.captionInPlace) private var captionInPlace

    var body: some View {
        // While the list crossfades, the sets as the screen has them now, in both copies, as
        // the line's labels do (`CaptionInPlace`).
        let marks = captionInPlace?.focus.sets ?? marks
        VStack(alignment: .leading, spacing: Spacing.xs) {
            ForEach(Array(marks.enumerated()), id: \.offset) { index, mark in
                let isLogged = mark.state == .logged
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
                .opacity(isLogged ? 1 : 0)
                .setTarget(isLogged && mark.opens ? .set(index) : nil, spoken: mark.spoken)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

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
