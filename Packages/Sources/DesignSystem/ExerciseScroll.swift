import SwiftUI

/// A finished workout's page: a header, its heart rate where there is any (`HeartRateChart`), and
/// its exercises, scrolled as one.
///
/// The chart goes up with the page as far as the bar and stays there, the rows going under it and
/// out in a short fade (`pinnedUnderBar()`), while the header fades out over it
/// (`fadesUnderBar()`), its first view as the Workouts list's title does and the rest sooner, gone
/// before they are under the back button. It never changes as the page
/// scrolls. At the accessibility sizes, and in a window too short for both, it scrolls away with
/// the rest.
public struct ExerciseScroll<Header: View, Rows: View>: View {
    private let trace: HeartRateTrace?
    private let isChartShown: Bool
    private let header: Header
    private let rows: Rows

    @State private var isTall = true
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// `isChartShown` is false while the chart has its room but is yet to come in. Each of the
    /// header's views fades under the bar on its own.
    public init(
        _ trace: HeartRateTrace?,
        isChartShown: Bool = true,
        @ViewBuilder header: () -> Header,
        @ViewBuilder rows: () -> Rows,
    ) {
        self.trace = trace
        self.isChartShown = isChartShown
        self.header = header()
        self.rows = rows()
    }

    private var isPinned: Bool {
        trace != nil && isTall && !dynamicTypeSize.isAccessibilitySize
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Group(subviews: header) { parts in
                    ForEach(parts) { part in
                        part.fadesUnderBar(
                            isPinned,
                            within: part.id == parts.first?.id ? .infinity : Spacing.lg,
                        )
                    }
                }
                .padding(.horizontal, Spacing.md)
                if let trace {
                    HeartRateChart(trace)
                        .padding(.horizontal, Spacing.md)
                        .padding(.top, Spacing.sm)
                        .padding(.bottom, Spacing.md)
                        .opacity(isChartShown ? 1 : 0)
                        .pinnedUnderBar(isPinned)
                        // Over the rows.
                        .zIndex(1)
                        .transition(.opacity)
                }
                rows
                    .padding(.horizontal, Spacing.md)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        // The chart brings its own.
        .scrollEdgeEffectHidden(isPinned, for: .top)
        .onGeometryChange(for: Bool.self) { $0.size.height >= leastPinnedHeight } action: {
            isTall = $0
        }
    }
}

/// The shortest area between the bars that the chart is held in.
private nonisolated let leastPinnedHeight: CGFloat = 480
