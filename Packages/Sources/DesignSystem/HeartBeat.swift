import SwiftUI

/// A heart that beats at the heart rate beside it: bright on each beat, then darker until the
/// next, its size and place never changing. A new reading takes the next beat, never the one
/// under way, so the pace shifts without a skip. With no reading, with Reduce Motion, and off
/// screen it stays bright and nothing runs.
///
/// Each beat is two short animations of the heart's own opacity, still between them, rather than
/// a view drawn again every frame: the Watch shows it through a whole workout.
struct HeartBeat: ViewModifier {
    /// Beats a minute; nil for a heart that doesn't beat.
    let rate: Int?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var isBright = true
    @State private var lastBeat: ContinuousClock.Instant?

    /// How dark it goes between beats: plainly darker, and still a red heart.
    private static let dark = 0.4

    func body(content: Content) -> some View {
        let rate = reduceMotion || scenePhase == .background ? nil : rate
        let pace = rate.map(HeartPace.init)
        content
            .animation(isBright ? .easeOut(duration: HeartPace.brightens) : pace?.darkening) {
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
            try? await clock.sleep(until: next + HeartPace.staysBright, tolerance: .zero)
            isBright = false
        }
    }
}

/// When a heart at some rate beats, and how fast it darkens after.
struct HeartPace: Equatable {
    /// From one beat to the next.
    let period: Duration

    static let brightens = 0.08
    static let staysBright = Duration.milliseconds(120)
    /// The longest it takes to darken, at a slow heart rate; at a fast one, over half the beat.
    private static let darkens = 0.35

    init(_ rate: Int) {
        period = .seconds(60) / min(max(rate, 30), 240)
    }

    var darkening: Animation {
        .easeOut(duration: min(Self.darkens, period / .seconds(1) * 0.55))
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

extension View {
    /// Beats as a heart at `rate` beats a minute (`HeartBeat`); still for nil.
    public func beats(at rate: Int?) -> some View {
        modifier(HeartBeat(rate: rate))
    }
}
