import DesignSystem
import SwiftUI
import WorkoutStore

/// The exercise's set bars, full width: one a set, or a pair for a set done a side at a time.
/// A bar's color fades on the change that turns it.
struct WatchBars: View {
    let bars: [[WatchFace.Bar]]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(bars.indices, id: \.self) { set in
                HStack(spacing: 2) {
                    ForEach(bars[set].indices, id: \.self) { side in
                        Capsule()
                            .fill(Self.color(of: bars[set][side]))
                            .frame(height: 3)
                    }
                }
            }
        }
        .watchAnimation(WatchMotion.change, value: bars)
        .accessibilityHidden(true)
    }

    static func color(of bar: WatchFace.Bar) -> Color {
        switch bar {
        case .done: .pp(.done)
        case .current: .pp(.accent)
        case .toDo: .pp(.toDo)
        }
    }
}
