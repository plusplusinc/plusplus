import SwiftUI

/// Where a bar's search is, from the round button at rest to the field across the bar and back
/// (`BarSearchField`), and so what the bar shows:
///
/// | Phase | Title | Item | Leading end | Field's end |
/// |---|---|---|---|---|
/// | `closed` | the bar's own | the search button alone | leading button | |
/// | `spanning` | the item's copy | across the bar | leading button | |
/// | `arriving` | none | across the bar | field | in the search button |
/// | `open` | none | across the bar | field | at rest |
/// | `meeting` | none | across the bar | field | in the search button |
/// | `closing` | the item's copy | across the bar | leading button | |
///
/// Opening goes down the table to `open`, closing on from there and back to `closed`. A close can
/// start while the field arrives, and an open while it closes, from `arriving`. An item that
/// spans the bar always, beside a leading button of its own, draws the copy at rest too and has
/// no need of `spanning`. A host may set `closed` itself, which ends the sequence
/// playing.
public nonisolated enum BarSearchPhase: Sendable {
    /// At rest, the field away.
    case closed
    /// One update with no motion, the item taking the bar's width and title before the field opens.
    case spanning
    /// The field stretching out of the leading end, already reaching into the search button, so
    /// the morph runs its end into the button's glass.
    case arriving
    /// At rest, the field across the bar.
    case open
    /// The field's end going back into the search button's glass. The field leaves the hierarchy
    /// at once, so its end has to be there before it goes.
    case meeting
    /// The field shrinking back into the leading end, the item still spanning the bar.
    case closing

    /// Whether the field is there, in the leading button's place.
    var showsField: Bool {
        switch self {
        case .arriving, .open, .meeting: true
        case .closed, .spanning, .closing: false
        }
    }

    /// Whether the item spans the bar, drawing a copy of the bar's title, which the host takes
    /// away.
    var spansBar: Bool {
        self != .closed
    }

    /// Whether the field's glass reaches on into the search button's, fused with it.
    var meetsButton: Bool {
        self == .arriving || self == .meeting
    }
}

/// One step of a bar's search opening or closing: the phase it goes to, how, and how long after
/// the step before it.
nonisolated struct BarSearchStep {
    let phase: BarSearchPhase
    /// Zero for the first step, which plays in the caller's turn.
    var delay = Duration.zero
    /// Nil for a swap with no motion.
    let animation: Animation?

    /// Opens the field from `phase`. An item not yet across the bar spans it first, alone: the
    /// field opens in the update after, when the item asks again from `spanning`.
    static func opening(
        from phase: BarSearchPhase,
        spansAlways: Bool,
        reduceMotion: Bool,
    ) -> [Self] {
        guard spansAlways || phase.spansBar else {
            return [Self(phase: .spanning, animation: nil)]
        }
        let motion: Animation = reduceMotion ? .fade : .tapChange
        return [
            Self(phase: .arriving, animation: motion),
            Self(phase: .open, delay: arrival, animation: motion),
        ]
    }

    /// Closes the field; with Reduce Motion it crossfades, its end never moving. The item gives
    /// the bar back its title once the field has gone.
    static func closing(reduceMotion: Bool) -> [Self] {
        guard !reduceMotion else {
            return [
                Self(phase: .closing, animation: .fade),
                Self(phase: .closed, delay: .seconds(Motion.fade), animation: nil),
            ]
        }
        return [
            Self(phase: .meeting, animation: .tapChange),
            // It starts slowly, so the field's end pulls off the search button's glass rather
            // than snapping off it: on `tapChange`, whose spring starts fast, the two parted
            // between one frame and the next.
            Self(
                phase: .closing,
                delay: meetingBeforeClose,
                animation: .easeInOut(duration: closingDuration),
            ),
            Self(phase: .closed, delay: .seconds(closingDuration), animation: nil),
        ]
    }

    /// How long the field's end takes to reach the search button, on `tapChange`.
    private static let arrival = Duration.seconds(0.22)
    /// How long the field's end takes to meet the search button before the field goes.
    private static let meetingBeforeClose = Duration.seconds(0.04)
    private static let closingDuration: TimeInterval = 0.28
}

/// The one task that plays a bar's search opening or closing. Its steps are timed on a clock from
/// each one's start, not by `withAnimation`'s completion, which sometimes runs before the first
/// frame. Not observed: nothing is drawn from it.
final class BarSearchSequence {
    private let sleep: (Duration) async throws -> Void
    private var task: Task<Void, Never>?

    /// `sleep` is a test's to step through.
    init(
        sleep: @escaping (Duration) async throws -> Void = {
            try await Task.sleep(for: $0, tolerance: .zero)
        },
    ) {
        self.sleep = sleep
    }

    /// Takes over from the sequence playing, if one is, and plays `steps` on `phase`, the first in
    /// the caller's turn. `onArrive` runs in the transaction that brings the field in. A phase
    /// something else set meanwhile, as a host closing the field, ends the sequence.
    func play(
        _ steps: [BarSearchStep],
        on phase: Binding<BarSearchPhase>,
        onArrive: @escaping () -> Void = { },
    ) {
        task?.cancel()
        guard let first = steps.first else { return }
        let show = { (step: BarSearchStep) in
            withAnimation(step.animation) {
                phase.wrappedValue = step.phase
                if step.phase == .arriving {
                    onArrive()
                }
            }
        }
        show(first)
        task = Task {
            var shown = first.phase
            for step in steps.dropFirst() {
                try? await sleep(step.delay)
                guard !Task.isCancelled, phase.wrappedValue == shown else { return }
                show(step)
                shown = step.phase
            }
        }
    }
}
