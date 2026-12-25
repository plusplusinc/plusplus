import SwiftUI

/// The app's colors the activity draws with, from this extension's copies of the design
/// system's colorsets (`ppAccent` and the rest), which follow the phone's appearance.
enum Ink {
    static let background = Color("ppBackground")
    static let primary = Color("ppTextPrimary")
    static let secondary = Color("ppTextSecondary")
    /// Green: what's active.
    static let accent = Color("ppAccent")
    /// `accent` for the caption's small words and numbers: darker in light, as in the app.
    static let accentThin = Color("ppAccentThin")
    /// Purple: done, and nothing else.
    static let done = Color("ppDone")
    /// A set still to do.
    static let toDo = Color("ppToDo")
    /// Red: the heart beside a heart rate, and nothing else.
    static let heartRate = Color("ppHeartRate")
}

extension WorkoutActivityState {
    /// The state as the card draws it past the content's stale date, which the app sets to a
    /// rest's or a "Start in"'s end, though the app is asleep and can't say so. Past a rest,
    /// the set it names is up, its bar green; a timed set's count runs from its own dates, and
    /// any other count is gone. Past a "Start in", it is gone, and the set's count runs. Past a
    /// timed set's count, the activity as its log leaves it, the rest after it or what's next.
    /// With nothing due to change, paused too, the stale date is when the heart rate stops being
    /// fresh, and the rest stays as it is. Past any stale date there is no heart rate, whose age
    /// isn't known by then.
    func drawn(isStale: Bool) -> Self {
        guard isStale else { return self }
        if !isPaused, let ended = whenCountEnds.first {
            return ended
        }
        var next = self
        next.heartRate = nil
        guard !isPaused else { return next }
        guard isResting else {
            next.startInEnd = nil
            return next
        }
        next.isResting = false
        next.isRestBeforeExercise = false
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

    /// The color of the island's key line: green while a set is up, gray while resting, paused
    /// or not, since a pause grays only the workout's time. Never purple, which says done, and
    /// a rest isn't.
    var tint: Color {
        isResting ? Ink.secondary : Ink.accent
    }

    /// The card's title: "Rest" resting before another exercise, else the line.
    var title: String {
        isRestBeforeExercise ? String(localized: "Rest") : line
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
        // Resting before another exercise, its place belongs to a set not begun.
        guard !isRestBeforeExercise else { return AttributedString() }
        let color: Color? = isFinishing ? Ink.done : isResting ? nil : Ink.accentThin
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

/// What's next, small: "next", dimmer, alone on the first line, and what it names, brighter,
/// whole on the second, so the word is always in one place; "last set" has no label and is one
/// line. Where it `joins`, short of room, the name's first words go up beside "next", the two
/// lines as even as its words allow, and never a third. With `nameRoom`, shorter still, each
/// line keeps at least that width and is cut with "…". With a detail, always three lines:
/// "next", the name, and the numbers, which stay whole while the name cuts to one line.
struct NextText: View {
    let next: WorkoutActivityState.Next
    var joins = false
    var nameRoom: CGFloat?
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        // Dimmer than the gray only while it reads: 4.5:1 or more with Increase Contrast on.
        let dimmer = Ink.secondary.opacity(contrast == .increased ? 1 : 0.7)
        let label = next.label.map { Text($0).foregroundStyle(dimmer) }
        let text = Text(next.text).foregroundStyle(next.label == nil ? Ink.secondary : Ink.primary)
        Group {
            if let detail = next.detail {
                VStack(alignment: .trailing, spacing: 2) {
                    if let label {
                        label.lineLimit(1).fixedSize()
                    }
                    name(text, lines: 1)
                    Text(detail)
                        .foregroundStyle(Ink.primary)
                        .lineLimit(1)
                        .fixedSize()
                }
            } else if let label, joins || nameRoom != nil,
                      let (head, tail) = Self.halves(of: next.text, after: next.label ?? "")
            {
                VStack(alignment: .trailing, spacing: 2) {
                    name(Text("\(label) \(Text(head).foregroundStyle(Ink.primary))"), lines: 1)
                    name(Text(tail).foregroundStyle(Ink.primary), lines: 1)
                }
            } else if let label {
                VStack(alignment: .trailing, spacing: 2) {
                    label.lineLimit(1).fixedSize()
                    name(text, lines: 1)
                }
            } else {
                text.lineLimit(1).fixedSize()
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// A name of two words or more in two parts, the first to stand after `label` on its line,
    /// split where the two lines come out nearest in length. The font is monospaced, so a
    /// line's characters are its width.
    static func halves(of name: String, after label: String) -> (String, String)? {
        let words = name.split(separator: " ")
        guard words.count > 1 else { return nil }
        let splits = (1 ..< words.count).map { count in
            (words[..<count].joined(separator: " "), words[count...].joined(separator: " "))
        }
        return splits.min { longest($0, label) < longest($1, label) }
    }

    private static func longest(_ halves: (String, String), _ label: String) -> Int {
        max(label.count + 1 + halves.0.count, halves.1.count)
    }

    /// The name whole, or, with `nameRoom`, in the width offered, at least that much, wrapping
    /// to `lines` and then cut.
    @ViewBuilder
    private func name(_ text: Text, lines: Int) -> some View {
        if let nameRoom {
            text
                .lineLimit(lines)
                .truncationMode(.tail)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
                .frame(
                    minWidth: nameRoom,
                    idealWidth: nameRoom,
                    maxWidth: .infinity,
                    alignment: .trailing,
                )
        } else {
            text.lineLimit(1).fixedSize()
        }
    }
}

/// The rest's bar, in place of the set bars resting before another exercise: one bar across
/// the width, the set bars' gray, filling with purple from the rest's start to its end, by
/// itself with the app asleep; held, as paused or skipped, at the share it had.
struct RestBar: View {
    let count: WorkoutActivityState.Count
    var height: CGFloat = 4

    var body: some View {
        Capsule()
            .fill(Ink.toDo)
            .frame(height: height)
            .overlay {
                if let held = count.held {
                    let length = count.end.timeIntervalSince(count.start)
                    ProgressView(value: length > 0 ? max(0, min(1, 1 - held / length)) : 1)
                        .progressViewStyle(.linear)
                } else {
                    // A date-relative progress view runs on its own in a Live Activity; it takes
                    // no custom style, so only its tint is ours.
                    ProgressView(timerInterval: count.start ... count.end, countsDown: false) {
                        EmptyView()
                    } currentValueLabel: {
                        EmptyView()
                    }
                }
            }
            .tint(Ink.done)
            .accessibilityHidden(true)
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

extension View {
    /// The card's one motion. Where one thing gives way to another in its place (a set's
    /// numbers to a rest's count, "Start in" to what's next), the old leaves upward as the new
    /// comes up under it, together, on the app's `.snappy`, as a counter turns: a crossfade
    /// left both half there in one place. A value changing within the same thing (a bar's
    /// color, the set's number, the time graying, a count running or given +15 s) changes
    /// where it is, as the system draws it. With Reduce Motion, the fade.
    func rolls(on key: some Hashable, reduceMotion: Bool) -> some View {
        id(key)
            .transition(reduceMotion ? .opacity : .push(from: .bottom))
            .animation(.snappy, value: key)
    }
}

/// A count the system runs from its dates with the app asleep, or its held seconds while
/// paused or not yet begun. A timer text fills whatever width it is given, so it is laid in the
/// room of its widest reading, "0:00", "00:00", or past an hour "0:00:00", leading-aligned.
struct CountText: View {
    let count: WorkoutActivityState.Count

    var body: some View {
        Text(Self.room(count.end.timeIntervalSince(count.start)))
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

    /// The widest reading of a count of `length` seconds.
    static func room(_ length: Double) -> String {
        length >= 3600 ? "0:00:00" : length >= 600 ? "00:00" : "0:00"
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

/// The heart rate, a small red heart and the number, at the size of the text around it: the font
/// is the caller's. The heart holds still, as nothing here can beat with the app asleep, and the
/// number rolls as the card's others do. Never cut: where it can't fit, the caller leaves it out.
struct HeartRateText: View {
    let beats: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Image(systemName: "heart.fill")
                .imageScale(.small)
                .foregroundStyle(Ink.heartRate)
            Text(beats.formatted())
                .fontWeight(.medium)
                .fontDesign(.monospaced)
                .foregroundStyle(Ink.primary)
                .rolls(on: beats, reduceMotion: reduceMotion)
        }
        .lineLimit(1)
        .fixedSize()
        .accessibilityElement(children: .ignore)
        // As the app's own button reads (`HeartRateStatus`, which this extension can't reach).
        .accessibilityLabel(Text("Heart rate, \(beats.formatted()) beats per minute"))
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
