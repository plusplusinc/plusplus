import SwiftUI

/// The top of a section's card on a rail: its name, in the exercises' column, gray so it stays
/// behind them. Unnamed, it stands in with a dimmer "Section name" where one could be given, and
/// shows nothing and takes no room where not, as in a workout.
public struct SectionHead: View {
    private let name: String
    private let showsPlaceholder: Bool
    @ScaledMetric(relativeTo: .body) private var nodeSize = railNodeSize

    public init(name: String, showsPlaceholder: Bool) {
        self.name = name
        self.showsPlaceholder = showsPlaceholder
    }

    public var body: some View {
        if name.isEmpty, !showsPlaceholder {
            Color.clear.frame(height: 0)
        } else {
            RailRowLayout(nodeSize: nodeSize) {
                RailNodeColumn()
                Text(name.isEmpty ? "Section name" : name)
                    .font(.ppRowTitle)
                    .foregroundStyle(.pp(name.isEmpty ? .textTertiary : .textSecondary))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, Spacing.md)
            .padding(.bottom, Spacing.sm + Spacing.xs)
        }
    }
}

/// An empty section's row: the green + on the rail's line, where its first exercise's node will
/// be.
public struct AddExerciseRow: View {
    @ScaledMetric(relativeTo: .body) private var nodeSize = railNodeSize

    public init() { }

    public var body: some View {
        RailRowLayout(nodeSize: nodeSize) {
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
