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

    /// Each face, as the button shows it.
    private static let faces: [HeartRateFace] = [
        .reading("124", rate: 124), .reading("68", rate: 68), .looking, .stopped, .missing,
        .notSetUp,
    ]

    /// Each face, as the button shows it.
    private static let faces: [HeartRateFace] = [
        .reading("124", rate: 124), .reading("68", rate: 68), .looking, .stopped, .missing,
        .notSetUp,
    ]

    @Test("Heart rate: three digits, two, and what stands for them, each centered in one width")
    func heartRate() {
        assertThemedSnapshots(
            of: list {
                ForEach(Self.faces.indices, id: \.self) { HeartRateLabel(Self.faces[$0]) }
            },
            width: Self.width,
        )
    }

    @Test("The heart rate's button: its popover open, and closed with each face")
    func heartRateButton() {
        assertThemedSnapshots(
            of: list {
                HeartRateButton(Self.faces[0], spoken: "", isOn: true) { }
                ForEach(Self.faces.indices, id: \.self) {
                    HeartRateButton(Self.faces[$0], spoken: "", isOn: false) { }
                }
            },
            width: Self.width,
            includingLight: true,
        )
    }
}

#endif
