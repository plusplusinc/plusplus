// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// What a workout's bar shows at its trailing end: the heart rate, and the time key's label.
/// The glass key around the time is the system's bar item, seen on the simulator.
@Suite("Workout time and heart rate labels")
struct WorkoutTimeLabelSnapshotTests {
    private static let width: CGFloat = 400

    /// Each label with a line at each end, so a width that differs shows.
    private func list(@ViewBuilder _ labels: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Group(subviews: labels()) { labels in
                ForEach(labels) { label in
                    label
                        .padding(.vertical, Spacing.xs)
                        .border(.pp(.separator))
                }
            }
        }
        .padding(Spacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.pp(.background))
    }

    @Test("Running, paused, and either icon flashing, all one width; past an hour, h:mm:ss")
    func time() {
        assertThemedSnapshots(
            of: list {
                WorkoutTimeLabel("04:12", isPaused: false)
                WorkoutTimeLabel("04:12", isPaused: true)
                WorkoutTimeLabel("04:12", isPaused: true, flash: .paused)
                WorkoutTimeLabel("04:12", isPaused: false, flash: .resumed)
                WorkoutTimeLabel("1:04:12", isPaused: true)
            },
            width: Self.width,
        )
    }

    @Test("Heart rate: three digits, two, and none, each centered in one width")
    func heartRate() {
        assertThemedSnapshots(
            of: list {
                HeartRateLabel("124")
                HeartRateLabel("68")
                HeartRateLabel(nil)
            },
            width: Self.width,
        )
    }

    @Test("The heart rate's button: its graph closed, open, and with no reading now")
    func heartRateButton() {
        assertThemedSnapshots(
            of: list {
                HeartRateButton("124", isOn: false) { }
                HeartRateButton("124", isOn: true) { }
                HeartRateButton("68", isOn: false) { }
                HeartRateButton(nil, isOn: false) { }
            },
            width: Self.width,
            includingLight: true,
        )
    }

    @Test("A running workout's graph: the newest reading marked, and a set picked")
    func runningGraph() {
        let trace = HeartRateTrace.sample(["Bench press", "Pull-up"], isRunning: true)
        assertThemedSnapshots(
            of: list {
                HeartRateChart(trace, height: 60)
                HeartRateChart(trace, picked: trace.marks[4], height: 60)
            },
            width: Self.width,
            includingLight: true,
        )
    }
}

#endif
