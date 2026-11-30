import SwiftUI

/// The app's colors the activity draws with, from this extension's copies of the design
/// system's colorsets (`ppAccent` and the rest), which follow the phone's appearance.
enum Ink {
    static let background = Color("ppBackground")
    static let primary = Color("ppTextPrimary")
    static let secondary = Color("ppTextSecondary")
    /// Green: what's active.
    static let accent = Color("ppAccent")
    /// Purple: done, and nothing else.
    static let done = Color("ppDone")
    /// A set still to do.
    static let toDo = Color("ppToDo")
}

extension WorkoutActivityState {
    /// The state as the card draws it past the content's stale date, which the app sets to a
    /// rest's or a "Start in"'s end, though the app is asleep and can't say so. Past a rest,
    /// the set it names is up, its bar green; a timed set's count runs from its own dates, and
    /// any other count is gone. Past a "Start in", it is gone, and the set's count runs.
    func drawn(isStale: Bool) -> Self {
        guard isStale, !isPaused else { return self }
        var next = self
        guard isResting else {
            next.startInEnd = nil
            return next
        }
        next.isResting = false
        next.count = nextCount
        next.nextCount = nil
        next.next = nextOnceUp
        next.nextOnceUp = nil
        if let set = bars.firstIndex(where: { $0.contains(.toDo) }),
           let side = bars[set].firstIndex(of: .toDo)
        {
            next.bars[set][side] = .current
        }
        return next
    }

    /// The color of the island's key line: green while a set is up, gray while resting or
    /// paused. Never purple, which says done, and a rest isn't.
    var tint: Color {
        isPaused || isResting ? Ink.secondary : Ink.accent
    }

    /// "Set 2 of 3", or "Round 2 of 3"; nil for an exercise of one set.
    var placeText: String? {
        place.map { "\($0.word) \($0.number.formatted()) of \($0.total.formatted())" }
    }

    /// Under the bars, where the set stands: "Set 2 of 3", "Set 1 of 3 Left", "Set 3 of 3 done",
    /// gray, but for the set's number and its side, in the color of the bar they name, as on
    /// the workout screen and the Watch: green while that set is up, purple once done; gray
    /// while resting, when the set named is still to do.
    var caption: AttributedString {
        let color: Color? = isFinishing ? Ink.done : isResting ? nil : Ink.accent
        var parts: [AttributedString] = []
        if let place {
            var number = AttributedString(place.number.formatted())
            number.foregroundColor = color
            var text = AttributedString("\(place.word) ") + number
                + AttributedString(" of \(place.total.formatted())")
            if isFinishing {
                text += AttributedString(" " + String(localized: "done"))
            }
            parts.append(text)
        }
        if let side {
            var text = AttributedString(side)
            text.foregroundColor = color
            parts.append(text)
        }
        return parts.enumerated().reduce(into: AttributedString()) { whole, part in
            if part.offset > 0 {
                whole += AttributedString(" ")
            }
            whole += part.element
        }
    }
}

/// What's next, small: "next", dimmer, then what it names, brighter, so the two read apart with
/// nothing between them; "last set" has no label. Where it `wraps`, "next" stands alone on the
/// first line and what it names stays whole on the second, a name never split from itself.
struct NextText: View {
    let next: WorkoutActivityState.Next
    let wraps: Bool

    var body: some View {
        let label = next.label.map { Text($0).foregroundStyle(Ink.secondary.opacity(0.7)) }
        let text = Text(next.text).foregroundStyle(next.label == nil ? Ink.secondary : Ink.primary)
        Group {
            if let label, wraps {
                VStack(alignment: .trailing, spacing: 2) {
                    label
                    text
                }
            } else if let label {
                Text("\(label) \(text)")
            } else {
                text
            }
        }
        .lineLimit(1)
        .fixedSize()
        .accessibilityElement(children: .combine)
    }
}

extension View {
    /// The activity's small gray text, the caption and what stands beside the large row: SF
    /// Mono at the footnote size, medium weight, as Apple's guidelines ask of a Live
    /// Activity's text.
    func smallText() -> some View {
        font(.footnote.weight(.medium))
            .fontDesign(.monospaced)
            .foregroundStyle(Ink.secondary)
    }
}

/// The set bars across the width: one per set, a pair of halves for a set done a side at a
/// time, purple done, green the one up, gray to do, paused or not.
struct ActivityBars: View {
    let bars: [[WorkoutActivityState.Bar]]
    var height: CGFloat = 4

    var body: some View {
        HStack(spacing: 6) {
            ForEach(bars.indices, id: \.self) { index in
                HStack(spacing: 3) {
                    ForEach(bars[index].indices, id: \.self) { side in
                        Capsule()
                            .fill(color(bars[index][side]))
                            .frame(height: height)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func color(_ bar: WorkoutActivityState.Bar) -> Color {
        switch bar {
        case .done: Ink.done
        case .current: Ink.accent
        case .toDo: Ink.toDo
        }
    }
}

/// A count the system runs from its dates with the app asleep, or its held seconds while
/// paused or not yet begun. A timer text fills whatever width it is given, so it is laid in the
/// room of its widest reading, "0:00" or "00:00", leading-aligned.
struct CountText: View {
    let count: WorkoutActivityState.Count

    var body: some View {
        Text(count.end.timeIntervalSince(count.start) >= 600 ? "00:00" : "0:00")
            .hidden()
            .overlay(alignment: .leading) {
                if let held = count.held {
                    Text(Self.text(held))
                } else {
                    Text(timerInterval: count.start ... count.end, countsDown: true)
                        .multilineTextAlignment(.leading)
                }
            }
            .monospacedDigit()
    }

    /// Whole seconds rounded up, so 0:00 shows only at the end, as the app's counts read; past
    /// an hour with the hours, "1:02:33", as a timer text reads it.
    static func text(_ seconds: Double) -> String {
        let whole = max(0, seconds).rounded(.up)
        return Duration.seconds(whole)
            .formatted(.time(pattern: whole >= 3600 ? .hourMinuteSecond : .minuteSecond))
    }
}

/// The workout's time, white, counting up from its start with the app asleep; paused, gray,
/// "Paused" and the time it stopped at.
struct WorkoutTime: View {
    let state: WorkoutActivityState
    /// Beside the island's camera there is no room for the word: a pause mark and the time.
    var isShort = false

    var body: some View {
        Group {
            if state.isPaused, isShort {
                HStack(spacing: 4) {
                    Image(systemName: "pause.fill")
                        .accessibilityLabel(Text("Paused"))
                    Text(CountText.text(state.heldTime))
                }
                .fixedSize()
            } else if state.isPaused {
                Text("Paused \(CountText.text(state.heldTime))")
            } else {
                // The room of its reading past an hour, "1:02:33", which a workout often runs to.
                Text("0:00:00")
                    .hidden()
                    .overlay(alignment: .trailing) {
                        Text(timerInterval: state.timeStart ... .distantFuture, countsDown: false)
                            .multilineTextAlignment(.trailing)
                    }
            }
        }
        .monospacedDigit()
        .foregroundStyle(state.isPaused ? Ink.secondary : Ink.primary)
    }
}

/// "Start in 0:04", small, before a timed set: its count runs to `startInEnd`. The font is the
/// caller's.
struct StartInText: View {
    let state: WorkoutActivityState

    var body: some View {
        if let end = state.startInEnd {
            HStack(spacing: 4) {
                Text("Start in")
                if let held = state.heldStartIn {
                    Text(CountText.text(held))
                } else {
                    Text("0:00")
                        .hidden()
                        .overlay(alignment: .leading) {
                            Text(timerInterval: min(.now, end) ... end, countsDown: true)
                                .multilineTextAlignment(.leading)
                        }
                }
            }
            .monospacedDigit()
            .foregroundStyle(Ink.secondary)
        }
    }
}
