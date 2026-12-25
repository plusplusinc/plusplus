import DesignSystem
import SwiftUI
import WorkoutStore

/// A finished workout in large figures (`WorkoutFigures`), and under them the chart of its heart
/// rate, opened and shut by a tap on the average.
struct FinishedFigures: View {
    let workoutSession: WorkoutSession
    let heartRate: FinishedHeartRate?
    /// Whether it is the other way from how it starts.
    @Binding var isChartTurned: Bool
    let startsOpen: Bool

    @Environment(\.locale) private var locale
    @Environment(\.pageScroll) private var pageScroll

    /// The chart, for the page to show all of as it opens.
    private static let chart = "Heart rate chart"

    private var isOpen: Bool {
        isChartTurned != startsOpen
    }

    var body: some View {
        let length = workoutSession.lengthFigure(locale: locale)
        let sets = workoutSession.setsDone
        FoldStack {
            WorkoutFigures(
                heartRate: heartRate.map(figure),
                length: .init(length.number, length.unit),
                sets: .init(
                    sets.formatted(.number.locale(locale)),
                    sets == 1 ? "set" : "sets",
                ),
                spoken: workoutSession.spokenFigures(locale: locale),
            )
            Fold(isOpen: isOpen && heartRate != nil) {
                if let heartRate {
                    HeartRateChart(heartRate.chart)
                        .padding(.top, Spacing.lg)
                }
            }
            .shownInScroll(as: Self.chart)
        }
    }

    private func figure(_ heartRate: FinishedHeartRate) -> WorkoutFigures.HeartRate {
        let average = heartRate.average.formatted(.number.locale(locale))
        return .init(
            .init(average, "avg bpm"),
            spoken: "Average heart rate \(average) beats per minute",
            isOpen: isOpen,
        ) {
            pageScroll.grow(isOpen ? nil : Self.chart) { isChartTurned.toggle() }
        }
    }
}
