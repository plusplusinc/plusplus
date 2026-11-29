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
    /// The state as the card draws it: past a rest's end (the content's stale date, which the
    /// app sets to it), the set it names is up, its bar green and the count gone, though the
    /// app is asleep and can't say so.
    func drawn(isStale: Bool) -> Self {
        guard isStale, isResting, !isPaused else { return self }
        var next = self
        next.isResting = false
        next.count = nil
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
}

/// The set bars across the width: one per set, a pair of halves for a set done a side at a
/// time, purple done, green the one up, gray to do, paused or not.
struct ActivityBars: View {
    let bars: [[WorkoutActivityState.Bar]]
    let isPaused: Bool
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

    /// Whole seconds rounded up, so 0:00 shows only at the end, as the app's counts read.
    static func text(_ seconds: Double) -> String {
        Duration.seconds(max(0, seconds).rounded(.up)).formatted(.time(pattern: .minuteSecond))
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
                Text("00:00")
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

/// "Start in 0:04", small, before a timed set: its count runs to `startInEnd`.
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
