import SwiftUI

/// What was done of a finished workout's open exercise: its sets as the current exercise's are
/// drawn, those done opening on a tap (`openSet`), an arrow where one went over or under its plan,
/// and any left undone a gray bar. A set with one side alone done (`halves`) has half its bar
/// purple. At the
/// accessibility sizes they are listed under their bars, one to a line.
public struct FinishedSets: View {
    private let marks: [SetMark]
    private let isPerSide: Bool
    private let halves: Set<Int>

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(_ marks: [SetMark], isPerSide: Bool, halves: Set<Int> = []) {
        self.marks = marks
        self.isPerSide = isPerSide
        self.halves = halves
    }

    public var body: some View {
        let done = marks.indices.filter { marks[$0].state == .logged }
        let progress = SetProgress(
            done: done.count,
            total: marks.count,
            sidesDone: isPerSide ? 0 : nil,
            doneSets: Set(done).subtracting(halves),
            halfSets: halves,
            spoken: "",
        )
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    SetSegments(progress: progress, isOnSet: false)
                    LoggedSets(marks: marks)
                }
            } else {
                SetLine(progress: progress, marks: marks, isOnSet: false)
            }
        }
        .setTargets()
    }
}

/// What a finished workout's title says under its name, when it was and how long it took: the
/// day in a purple pill, where the workout screen has its own, and "42 min" beside it. It opens
/// nothing, and VoiceOver reads it as text.
public struct FinishedDay: View {
    private let day: String
    private let length: String
    private let spoken: String

    public init(day: String, length: String, spoken: String) {
        self.day = day
        self.length = length
        self.spoken = spoken
    }

    public var body: some View {
        HStack(spacing: Spacing.sm) {
            Text(day)
                .fontWeight(.semibold)
                .foregroundStyle(.pp(.background))
                .padding(.horizontal, Spacing.md - Spacing.xs)
                .padding(.vertical, Spacing.xs + Spacing.xxs)
                .background(.pp(.done), in: .capsule)
            Text(AttributedString.monoNumbers(length, font: .ppRowDetailNumber))
                .foregroundStyle(.pp(.textSecondary))
        }
        .font(.ppRowDetail)
        .lineLimit(1)
        .minimumScaleFactor(0.55)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }
}

#Preview {
    VStack(alignment: .leading, spacing: Spacing.lg) {
        FinishedDay(day: "Thu, Dec 24", length: "42 min", spoken: "")
        FinishedSets(
            [
                SetMark(full: "5×55", short: "5", state: .logged, opens: true),
                SetMark(full: "4×55", short: "4", state: .logged, opens: true, standing: .less),
            ],
            isPerSide: false,
        )
        NextTimeHeading(.useDone) { }
        StepFigures(
            [
                .init(
                    id: 0,
                    number: "6–10",
                    unit: "reps",
                    was: "was 8",
                    spoken: "",
                    canGoUp: true,
                    canGoDown: true,
                ),
                .init(
                    id: 1,
                    number: "55",
                    unit: "lb",
                    was: nil,
                    spoken: "",
                    canGoUp: true,
                    canGoDown: false,
                ),
            ],
            step: { _, _ in },
            open: { _ in },
        )
    }
    .padding()
    .background(Color.pp(.background))
}
