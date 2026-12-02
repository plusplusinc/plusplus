import SwiftUI

/// A row of an order a hold rearranges (`ReorderStack`), such as Routine's workouts: a six-dot
/// grip (`DotGrip`) at its leading edge, as the sign that it moves, then `Spacing.md` before
/// its name, and under it one gray line of up to two lines, its length, " · ", and the names of
/// the exercises it is given as `named` (all of them unless given), in order, as many as fit,
/// with "+N" counting every exercise not named, never an ellipsis; and a chevron at its trailing
/// edge, as the sign that it opens. Grip and chevron sit centered on the row. Given a `lead`,
/// the line starts with it, green while `isUp` ("Up today", "Up next"), gray otherwise ("Up
/// Thursday"). At the accessibility sizes the line wraps whole, every `named` exercise named.
/// Inset above and below as a Workouts row is. The line under it, as the app's lists draw it,
/// is left off its held card. Not `isMovable` (Routine's while Shuffle is on), there is no
/// grip: it fades as its room closes, the name sliding to the leading edge, and back.
///
/// VoiceOver reads it as one element: its place, while it moves, and name, then `spokenLead` or the
/// lead, the
/// length, and every exercise, named on the line or not, in order.
public struct OrderRow: View {
    private let place: Int
    private let title: String
    private let isMovable: Bool
    private let lead: String?
    private let spokenLead: String?
    private let isUp: Bool
    private let length: String?
    private let exercises: [String]
    private let named: [String]
    @Environment(\.isOnCard) private var isOnCard
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        place: Int,
        title: String,
        isMovable: Bool = true,
        lead: String? = nil,
        spokenLead: String? = nil,
        isUp: Bool = false,
        length: String? = nil,
        exercises: [String] = [],
        named: [String]? = nil,
    ) {
        self.place = place
        self.isMovable = isMovable
        self.title = title
        self.lead = lead
        self.spokenLead = spokenLead
        self.isUp = isUp
        self.length = length
        self.exercises = exercises
        self.named = named ?? exercises
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 0) {
            if isMovable {
                GripPlace { DotGrip() }
                    .transition(.opacity)
            }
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
        // The grip's room closes, or opens, as it fades, the name sliding with it; with Reduce
        // Motion, the row changes at once.
        .animation(reduceMotion ? nil : .snappy, value: isMovable)
        .padding(.vertical, Spacing.md)
        .overlay(alignment: .bottom) { RowLine().opacity(isOnCard ? 0 : 1) }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isMovable ? "\(place), \(title)" : title)
        .accessibilityValue(spoken)
    }

    /// The line: whole at the accessibility sizes; otherwise the first candidate that fits two
    /// lines, as the system lays it out, in two lines' room, so every row is as tall.
    @ViewBuilder
    private var detail: some View {
        let candidates = Self.exerciseCandidates(named, of: exercises.count)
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

    /// The exercises as the line may read them, longest first: every name in `named`, then each
    /// fewer, each with "+N" for the `total` not named, down to "+N" alone, so the line never
    /// truncates a name.
    static func exerciseCandidates(_ named: [String], of total: Int) -> [String] {
        guard total > 0 else { return [""] }
        let named = named.prefix(total)
        let names = stride(from: named.count, through: 1, by: -1).map { shown in
            let rest = total - shown
            return named.prefix(shown).joined(separator: ", ") + (rest > 0 ? " +\(rest)" : "")
        }
        return names + ["+\(total)"]
    }
}

/// An `OrderRow`'s grip's place, holding `mark` centered where the grip is, and `Spacing.md`
/// after it: what lines a list's last row, such as Routine's "Add workout" with its +, up with
/// the names above it. A mark wider than the grip reaches past it on both sides, its center on
/// the grip's.
public struct GripPlace<Mark: View>: View {
    private let mark: Mark

    public init(@ViewBuilder mark: () -> Mark) {
        self.mark = mark()
    }

    public var body: some View {
        DotGrip()
            .hidden()
            .overlay { mark }
            .padding(.trailing, Spacing.md)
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
