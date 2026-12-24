import SwiftUI

/// A heart that beats at the heart rate beside it: bright on each beat, then a little darker
/// until the next, its size and place never changing. It is there to be found, not to draw the
/// eye from the set: a slight change, with no sharp edge to it. A new reading takes the next beat,
/// never the one under way, so the pace shifts without a skip. With no reading, with Reduce
/// Motion, and with the app away it stays bright and nothing runs.
///
/// Each beat is two short animations of the heart's own opacity, still between them, rather than
/// a view drawn again every frame: the Watch shows it through a whole workout.
struct HeartBeat: ViewModifier {
    /// Beats a minute; nil for a heart that doesn't beat.
    let rate: Int?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.heartsBeat) private var heartsBeat
    @Environment(\.scenePhase) private var scenePhase
    @State private var isBright = true
    @State private var lastBeat: ContinuousClock.Instant?

    /// How dark it goes between beats: at 0.4 it drew the eye through a whole workout.
    private static let dark = 0.72

    func body(content: Content) -> some View {
        let rate = reduceMotion || !heartsBeat || scenePhase == .background ? nil : rate
        let pace = rate.map(HeartPace.init)
        content
            .animation(isBright ? pace?.brightening : pace?.darkening) {
                $0.opacity(isBright ? 1 : Self.dark)
            }
            .task(id: rate) {
                guard let pace else {
                    isBright = true
                    return
                }
                await beat(at: pace)
            }
    }

    private func beat(at pace: HeartPace) async {
        let clock = ContinuousClock()
        while !Task.isCancelled {
            let next = pace.next(after: lastBeat, now: clock.now)
            guard await (try? clock.sleep(until: next, tolerance: .zero)) != nil else { return }
            lastBeat = next
            isBright = true
            // Cut short by a new reading, it darkens now rather than staying bright a beat.
            try? await clock.sleep(until: next + pace.untilDarkening, tolerance: .zero)
            isBright = false
        }
    }
}

/// When a heart at some rate beats, and how fast it darkens after.
struct HeartPace: Equatable {
    /// From one beat to the next.
    let period: Duration

    /// The longest it takes to brighten and to darken, at a slow heart rate; at a fast one, a
    /// share of the beat each.
    private static let brightens = 0.2
    private static let darkens = 0.5

    init(_ rate: Int) {
        period = .seconds(60) / min(max(rate, 30), 240)
    }

    var brightening: Animation {
        let time = untilDarkening / .seconds(1)
        return .easeInOut(duration: time)
    }

    /// From a beat to where it is brightest, and darkens from.
    var untilDarkening: Duration {
        min(.seconds(Self.brightens), period * 0.3)
    }

    var darkening: Animation {
        let time = min(Self.darkens, period / .seconds(1) * 0.6)
        return .easeInOut(duration: time)
    }

    /// The next beat: a period after the last, or now for the first and after a pause.
    func next(
        after last: ContinuousClock.Instant?,
        now: ContinuousClock.Instant,
    ) -> ContinuousClock.Instant {
        guard let last else { return now }
        return max(last + period, now)
    }
}

extension EnvironmentValues {
    /// Whether the hearts within beat; false for ones out of sight.
    @Entry public var heartsBeat = true
}

extension View {
    /// Beats as a heart at `rate` beats a minute (`HeartBeat`); still for nil.
    public func beats(at rate: Int?) -> some View {
        modifier(HeartBeat(rate: rate))
    }
}
