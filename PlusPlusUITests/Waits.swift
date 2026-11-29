import XCTest

extension XCUIElement {
    /// XCTest's waits check their condition about once a second, the first time a second after
    /// they start, so each wait for something that came a moment later cost a second. These
    /// read `exists` until it holds, a query at a time.
    func appears(within timeout: TimeInterval = 2) -> Bool {
        reading(exists, becoming: true, within: timeout)
    }

    func disappears(within timeout: TimeInterval = 2) -> Bool {
        !reading(exists, becoming: false, within: timeout)
    }

    /// Whether the element stays out of the tree for `timeout`, which a passing check waits out
    /// in full. A sheet, the drawer, or a row's swipe actions that do come are there at the
    /// first read after what brings them returns (Xcode Cloud run 494's positive checks), so
    /// half a second gives one that came late about ten reads to show on Xcode Cloud.
    func staysAway(for timeout: TimeInterval = 0.5) -> Bool {
        !appears(within: timeout)
    }

    /// Whether the element has stopped moving: its frame unchanged for `still` seconds, from a
    /// frame first seen within the timeout (`settling`), so a pass can take up to `still` past
    /// it. A row's place on the rail
    /// opens frame by frame, and where a view takes taps moves with it, so a tap read from a frame
    /// mid-move lands where the row is going.
    func settles(still: TimeInterval = 0.25, within timeout: TimeInterval = 2) -> Bool {
        settling(frame, still: still, within: timeout)
    }

    /// The element's value once it is `expected`, or its last value after the timeout. Typing
    /// can return before the app has handled every key, so a check that reads the screen after
    /// typing waits for the value first.
    func value(becoming expected: String, within timeout: TimeInterval = 2) -> String? {
        reading(value as? String, becoming: expected, within: timeout)
    }

    /// The element's label once it is `expected`, or its last label after the timeout.
    func label(becoming expected: String, within timeout: TimeInterval = 2) -> String {
        reading(label, becoming: expected, within: timeout)
    }

    /// Taps the title to edit it, and waits for the `_` at its end, where the app puts the caret
    /// once focus lands, which can come after keys sent at once.
    @MainActor
    func tapToEditAtEnd(keyboard: XCUIElement) throws {
        tap()
        XCTAssertTrue(keyboard.appears())
        let field = frame
        _ = try Ink.withCursor { try Ink.ofTitle(in: field) } until: { ink, cursor in
            ink.missAtEnd(cursor)
        }
    }

    /// Taps the title to edit it at its end, deletes `old`, and types `name`; with no Return in
    /// `name`, the edit stays open. Deletes from the end, not ⌘A, which has hidden the keyboard on
    /// Xcode Cloud.
    @MainActor
    func typeOver(_ old: String, with name: String, keyboard: XCUIElement) throws {
        try tapToEditAtEnd(keyboard: keyboard)
        XCTAssertEqual(value(becoming: old), old)
        typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count) + name)
    }
}

/// What `read` reads once it is `expected`, or its last reading after the timeout, for
/// `XCTAssertEqual` to show.
@MainActor
func reading<Value: Equatable>(
    _ read: @autoclosure () -> Value,
    becoming expected: Value,
    within timeout: TimeInterval,
    now: () -> Date = { .now },
) -> Value {
    reading(read(), until: { $0 == expected }, within: timeout, now: now)
}

/// What `read` reads once `done` holds for it, or its last reading after the timeout, by the
/// times `now` gives. On a slow runner one accessibility query can take longer than the whole
/// timeout (5.3 s on GitHub run 40232167147), so the timeout counts from the first read's
/// answer, and the last word goes to a read asked at or past the deadline, never to a slow one
/// asked before it.
@MainActor
func reading<Value>(
    _ read: @autoclosure () throws -> Value,
    until done: (Value) throws -> Bool,
    within timeout: TimeInterval,
    now: () -> Date = { .now },
) rethrows -> Value {
    var last = try read()
    let deadline = now().addingTimeInterval(timeout)
    while try !done(last) {
        let asked = now()
        last = try read()
        if asked >= deadline {
            break
        }
    }
    return last
}

/// Whether what `read` reads stops changing for `still` seconds, by the times `now` gives. The
/// timeout counts from the first read's answer, and two reads are always compared: on a slow
/// runner one accessibility query can take longer than the whole timeout. A value first seen
/// by a read asked before the deadline gets its `still` seconds to show it stopped, even when
/// that read answers past the deadline; a change seen by a read asked at or past it ends the
/// wait.
@MainActor
func settling<Value: Equatable>(
    _ read: @autoclosure () -> Value,
    still: TimeInterval,
    within timeout: TimeInterval,
    now: () -> Date = { .now },
) -> Bool {
    var last = read()
    var since = now()
    let deadline = since.addingTimeInterval(timeout)
    while true {
        let asked = now()
        let next = read()
        let at = now()
        if next != last {
            guard asked < deadline else { return false }
            (last, since) = (next, at)
        } else if at.timeIntervalSince(since) >= still {
            return true
        }
    }
}

/// What `read` reads once it differs from its first reading, or its last reading after
/// `duration`, by the times `now` gives. The window is `reading`'s timeout, so a slow read still
/// leaves the whole window of reads to compare.
@MainActor
func watching<Value: Equatable>(
    _ read: @autoclosure () -> Value,
    for duration: TimeInterval,
    now: () -> Date = { .now },
) -> Value {
    let start = read()
    return reading(read(), until: { $0 != start }, within: duration, now: now)
}

/// The frames of `elements` once any of them moves, or as they are after `duration`. Whether
/// something stays put after a change shows only by watching it for a while: UIKit can move a
/// view a moment later, as it scrolls a focused field once the keyboard has risen.
@MainActor
func watchFrames(of elements: [XCUIElement], for duration: TimeInterval) -> [CGRect] {
    watching(elements.map(\.frame), for: duration)
}
