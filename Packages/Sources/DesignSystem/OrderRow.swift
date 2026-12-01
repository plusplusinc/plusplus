import SwiftUI

/// A row of an order a hold rearranges (`ReorderStack`), such as Routine's workouts: a six-dot
/// grip (`DotGrip`) in the rail column, where a rail row's node is, as the sign that it moves;
/// its name, and under it one gray line of up to two lines, its length, " · ", and its
/// exercises' names in order, as many as fit with "+N" for the rest, never an ellipsis; and a
/// chevron trailing, as the sign that it opens. Grip and chevron sit centered on the row. Given
/// a `lead`, the line starts with it, green while `isUp` ("Up today", "Up next"), gray
/// otherwise ("Up Thursday"). At the accessibility sizes the line wraps whole, every exercise
/// named. Inset above and below as a Workouts row is. The line under it, as the app's lists
/// draw it, is left off its held card.
///
/// VoiceOver reads it as one element: its place and name, then `spokenLead` or the lead, the
/// length, and every exercise.
public struct OrderRow: View {
    private let place: Int
    private let title: String
    private let lead: String?
    private let spokenLead: String?
    private let isUp: Bool
    private let length: String?
    private let exercises: [String]
    @Environment(\.isOnCard) private var isOnCard
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(
        place: Int,
        title: String,
        lead: String? = nil,
        spokenLead: String? = nil,
        isUp: Bool = false,
        length: String? = nil,
        exercises: [String] = [],
    ) {
        self.place = place
        self.title = title
        self.lead = lead
        self.spokenLead = spokenLead
        self.isUp = isUp
        self.length = length
        self.exercises = exercises
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 0) {
            PlaceColumn { DotGrip() }
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(title)
                    .font(.ppWorkoutName)
                    .foregroundStyle(.pp(.textPrimary))
                    .frame(maxWidth: .infinity, alignment: .leading)
                detail
            }
            Image(systemName: "chevron.right")
                .font(.ppRowDetail.weight(.semibold))
                .foregroundStyle(.pp(.textTertiary))
                .padding(.leading, Spacing.md)
                .accessibilityHidden(true)
        }
        // The held card is inset from the row's ends as far as its node column is from the
        // leading end, a little under `Spacing.sm`: this keeps the chevron inside it.
        .padding(.trailing, Spacing.md)
        .padding(.vertical, Spacing.md)
        .overlay(alignment: .bottom) { RowLine().opacity(isOnCard ? 0 : 1) }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(place), \(title)")
        .accessibilityValue(spoken)
    }

    /// The line: whole at the accessibility sizes; otherwise the first candidate that fits two
    /// lines, as the system lays it out, in two lines' room, so every row is as tall.
    @ViewBuilder
    private var detail: some View {
        let candidates = Self.exerciseCandidates(exercises)
        if dynamicTypeSize.isAccessibilitySize {
            line(candidates.first ?? "")
        } else {
            Text(verbatim: " \n ")
                .font(.ppRowDetail)
                .frame(maxWidth: .infinity, alignment: .leading)
                .hidden()
                .overlay(alignment: .topLeading) {
                    ViewThatFits(in: .vertical) {
                        ForEach(candidates, id: \.self) { exercises in
                            line(exercises).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
        }
    }

    private func line(_ exercises: String) -> Text {
        let gray = [length, exercises.isEmpty ? nil : exercises].compactMap(\.self)
            .joined(separator: " · ")
        let rest = Text(AttributedString.monoNumbers(gray, font: .ppRowDetailNumber))
            .foregroundStyle(.pp(.textSecondary))
        guard let lead else { return rest.font(.ppRowDetail) }
        let leading = Text(lead + (gray.isEmpty ? "" : " · "))
            .foregroundStyle(.pp(isUp ? .accent : .textSecondary))
        return Text("\(leading)\(rest)").font(.ppRowDetail)
    }

    private var spoken: String {
        ([spokenLead ?? lead, length] + exercises).compactMap(\.self).joined(separator: ", ")
    }

    /// The exercises as the line may read them, longest first: every name, then each fewer
    /// with "+N" for the rest, down to "+N" alone, so the line never truncates a name.
    static func exerciseCandidates(_ exercises: [String]) -> [String] {
        guard !exercises.isEmpty else { return [""] }
        let shorter = (1 ..< exercises.count).reversed().map { shown in
            exercises.prefix(shown).joined(separator: ", ") + " +\(exercises.count - shown)"
        }
        return [exercises.joined(separator: ", ")] + shorter + ["+\(exercises.count)"]
    }
}

#Preview {
    struct Item: Identifiable {
        let id: Int
        let title: String
        var lead: String?
        let length: String
        let exercises: [String]
    }
    let items = [
        Item(id: 1, title: "Push", length: "45 min", exercises: [
            "Bench press", "Overhead press", "Incline dumbbell press", "Lateral raise",
            "Triceps pushdown",
        ]),
        Item(id: 2, title: "Pull", lead: "Up next", length: "40 min", exercises: [
            "Pull-up", "Barbell row", "Face pull", "Biceps curl",
        ]),
        Item(id: 3, title: "Legs", length: "50 min", exercises: ["Back squat", "Calf raise"]),
    ]
    return ReorderStack(items, onMove: { _ in }, row: { item in
        OrderRow(
            place: item.id,
            title: item.title,
            lead: item.lead,
            isUp: item.lead != nil,
            length: item.length,
            exercises: item.exercises,
        )
    })
    .padding(.horizontal, Spacing.md)
    .frame(maxHeight: .infinity, alignment: .top)
    .background(Color.pp(.background))
}
