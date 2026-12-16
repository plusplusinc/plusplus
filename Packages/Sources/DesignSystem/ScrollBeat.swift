import SwiftUI

/// How far a list is scrolled and its scroll phase, which the list reports, and a scroll in a
/// sequence that the next beat waits for. An animated scroll's `withAnimation` completion runs at
/// once, as the scroll is not a SwiftUI animation, so the beat waits for the scroll to stop: the
/// first idle phase reported. Not before: a scroll set while the spring still settles around its
/// end, a point or two either side of it, is undone by it. Not observed: nothing is drawn from it.
public final class ScrollBeat {
    /// How far the list is scrolled.
    public private(set) var scrolledY: CGFloat = 0
    /// The list's scroll phase.
    public private(set) var phase = ScrollPhase.idle
    /// The beat waiting for the scroll to stop, and what gives it up.
    private var waiting: CheckedContinuation<Void, Never>?
    private var giveUp: Task<Void, Never>?
    /// Where the list last reported reaching a scroll asked for. A scroll asked for there again,
    /// as a landing asked for each layout pass is, has already been reached.
    private var reachedY: CGFloat?
    /// Whether the list has moved off `reachedY` by a scroll of its own, such as a status-bar
    /// tap's, since reaching it.
    private var hasLeftReached = false
    /// The content's height as last reported, and whether that report changed it with no move.
    private var contentHeight: CGFloat?
    private var isResizing = false
    /// The furthest the list scrolls, as last reported.
    private var endY: CGFloat?
    /// Where a jump asked for with `jumped(to:)` goes, until the list reports moving.
    private var landing: CGFloat?

    public init() { }

    /// Whether the list is pulled down past its top, rubber-banding.
    public var isPastTop: Bool {
        scrolledY < 0
    }

    /// Whether a finger is on the list, scrolling it or about to.
    public var isFingerOn: Bool {
        phase == .interacting || phase == .tracking
    }

    /// Whether the list is at its top, so there is nothing to scroll.
    public var isListAtTop: Bool {
        scrolledY < 0.5
    }

    /// Scrolls with `scroll`, then returns once the list reports it has stopped, or once
    /// `giveUp` returns, whichever is first, or at once if the task is cancelled: a scroll that
    /// never reports stopping does not hold the sequence forever.
    public func settled(
        after scroll: () -> Void,
        orWhen giveUp: @escaping @MainActor () async -> Void,
    ) async {
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                finishWaiting()
                waiting = continuation
                scroll()
                self.giveUp = Task {
                    await giveUp()
                    // Cancelled, this wait has already ended, and another may have begun.
                    if !Task.isCancelled {
                        finishWaiting()
                    }
                }
            }
        } onCancel: {
            Task { @MainActor in self.finishWaiting() }
        }
    }

    /// Notes a scroll just asked for, with no animation, to `y`: until the list reports moving,
    /// or a finger or an animated scroll takes it, `isJumping`. What reads where a row is in the
    /// passes between reads it from before the jump. A jump to where the list already is, as
    /// far as it scrolls, is none.
    public func jumped(to y: CGFloat) {
        let target = min(max(y, 0), endY ?? y)
        landing = abs(target - scrolledY) < 1 ? nil : target
    }

    /// Whether a jump asked for with `jumped(to:)` is still to be reported.
    public var isJumping: Bool {
        landing != nil
    }

    /// Whether the list rests on `y` or is on its way there: `position` was last scrolled to `y`
    /// and the list has not yet reported getting there, or got there and has not moved off it by
    /// a scroll of its own; else the list reports `y`. A scroll asked for is reported a frame or
    /// more later, after the next layout may have moved what it was aimed at. A scroll the app
    /// did not ask for, such as a status-bar tap's to the top, leaves `position` where it was
    /// and reports no phase, so once it moves the list off, only the report counts.
    ///
    /// A move as the content's height changes is not one of those: the scroll view keeps what
    /// shows in place as its content resizes, in a report after the height's own, as when the
    /// text size changes, each step of the accessibility audit's included. Counted as a scroll
    /// away, it left a list landed on a row wherever the resize put it, whenever the move came
    /// in before the row's new place.
    public func rests(on y: CGFloat, asked position: ScrollPosition) -> Bool {
        // A finger's scroll also clears `y` (iOS 27.2); the documented flag doesn't rely on it.
        guard !position.isPositionedByUser, let asked = position.y,
              !hasLeftReached || reachedY.map({ abs($0 - asked) >= 1 }) ?? true
        else {
            return abs(scrolledY - y) < 1
        }
        return abs(asked - y) < 1
    }

    /// The list reports how far it is scrolled and how tall its content is; `position` is the
    /// scroll last asked for, which the list may have just reached.
    public func listMoved(to extent: ScrollExtent, asked position: ScrollPosition) {
        let moved = abs(extent.scrolledY - scrolledY) >= 1
        let resized = contentHeight.map { abs($0 - extent.contentHeight) >= 1 } ?? false
        scrolledY = extent.scrolledY
        contentHeight = extent.contentHeight
        endY = extent.endY
        if moved {
            landing = nil
        }
        if let y = position.y, abs(scrolledY - y) < 1 {
            reachedY = y
            hasLeftReached = false
        } else if moved, !resized, !isResizing {
            // Not resized in this report or the one before: a scroll of its own.
            hasLeftReached = true
        }
        // The scroll view's move for a height's change comes in the report after it, or none.
        isResizing = resized && !moved
    }

    public func phaseChanged(to phase: ScrollPhase) {
        self.phase = phase
        if phase != .idle {
            landing = nil
        }
        if phase == .idle {
            finishWaiting()
        }
    }

    private func finishWaiting() {
        giveUp?.cancel()
        giveUp = nil
        waiting?.resume()
        waiting = nil
    }
}
