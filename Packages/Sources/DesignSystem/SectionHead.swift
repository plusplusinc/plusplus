import SwiftUI

/// The top of a section's card on a rail: its name, in the exercises' column, gray so it stays
/// behind them. Unnamed, it stands in with a dimmer "Section name" where one could be given, and
/// shows nothing where not, as in a workout: only what a card keeps over its first line, which a
/// row's own inset makes as much over an exercise as it is over a name.
public struct SectionHead: View {
    private let name: String
    private let showsPlaceholder: Bool

    public init(name: String, showsPlaceholder: Bool) {
        self.name = name
        self.showsPlaceholder = showsPlaceholder
    }

    private var isShown: Bool {
        !name.isEmpty || showsPlaceholder
    }

    /// The name is always there, seen or not: put in as End's list moves, it was drawn where it
    /// would end, with the exercise still passing over it.
    public var body: some View {
        RailColumns {
            RailNodeColumn()
            Text(name.isEmpty ? "Section name" : name)
                .font(.ppRowTitle)
                .foregroundStyle(.pp(name.isEmpty ? .textTertiary : .textSecondary))
                .fixedSize(horizontal: false, vertical: true)
                // The exercise under it moves up into its place, and back.
                .animation(isShown ? .fadeAfterOut : .fadeOut) { $0.opacity(isShown ? 1 : 0) }
        }
        .padding(.top, Spacing.md)
        .padding(.bottom, Spacing.sm + Spacing.xs)
        .frame(height: isShown ? nil : Spacing.sm, alignment: .top)
        .accessibilityShown(isShown)
    }
}

/// An empty section's row: the green + on the rail's line, where its first exercise's node will
/// be.
public struct AddExerciseRow: View {
    public init() { }

    public var body: some View {
        RailColumns {
            RailNodeColumn { GreenPlus().font(.ppRowTitle) }
            Text("Add exercise")
                .font(.ppRowTitle)
                .foregroundStyle(.pp(.textPrimary))
                .modifier(RailRowContentFrame())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#Preview {
    VStack(alignment: .leading, spacing: 0) {
        SectionHead(name: "Warm-up", showsPlaceholder: true)
        AddExerciseRow()
        SectionHead(name: "", showsPlaceholder: true)
    }
    .padding(Spacing.sm)
    .background(Color.pp(.surface))
    .padding()
    .background(Color.pp(.background))
}
