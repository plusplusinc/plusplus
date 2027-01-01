import SwiftUI

extension View {
    /// Words giving way to other words in their place, as a Routine row's day line going from
    /// "Thursday" to "Today": the old leave upward as the new come up under them, whole and
    /// together, on `.roll`, the pace a number's digit turns at (`rollsCharacters(on:)`),
    /// whatever the change around them animates on; their color goes with them. Whole, not a
    /// character at a time: letters differ in width, so the ones two words share slid sideways
    /// as the rest turned, and the word read as a jumble mid-way (2026-12-03). Put it on the
    /// words inside a container that holds both while they pass, such as a `ZStack`. With
    /// `reduceMotion`, the two crossfade on `.fade`.
    ///
    /// A method on the words themselves, not a `ViewModifier`: a modifier's `content` is the
    /// current content, so the going copy drew the new words.
    public func rollsWords(on key: some Hashable, reduceMotion: Bool) -> some View {
        id(key)
            .transition(
                reduceMotion
                    ? .opacity.animation(.fade)
                    : .push(from: .bottom).animation(.roll),
            )
    }

    /// A number turning to a new one in its place, as a counter does: the characters the two
    /// readings share stay where they are, and only the ones that change roll, on `.roll`,
    /// whatever curve the change around them animates on, as the set's number on the workout
    /// screen ("Set 1 of 3" to "Set 2 of 3"). With `number`,
    /// the changing characters roll the way it went, up or down. Put it on one `Text` whose
    /// string changes. It rolls only inside an animated change: one made at once lands at once.
    /// With `reduceMotion`, the readings crossfade on `.fade`. Words roll whole
    /// (`rollsWords(on:)`).
    public func rollsCharacters(
        on reading: some Equatable,
        number: Double? = nil,
        reduceMotion: Bool,
    ) -> some View {
        contentTransition(ValueText.transition(rolling: number, reduceMotion: reduceMotion))
            .transaction(value: reading) {
                if $0.animation != nil {
                    $0.animation = reduceMotion ? .fade : .roll
                }
            }
    }
}

/// Which words stand in a `RollingLines`, by number: the next for another subject's words that
/// read differently. The same words stay, still, under another subject, and one subject's own
/// change, a rename or an edit, lands in the words standing.
struct WordsStanding {
    private var number = 0
    private var subject: String?
    private var text: String

    init(subject: String?, text: String) {
        self.subject = subject
        self.text = text
    }

    mutating func follow(subject: String?, text: String) -> Int {
        if subject != self.subject, text != self.text {
            number += 1
        }
        (self.subject, self.text) = (subject, text)
        return number
    }
}

/// A row's words, its name or a part of its detail line, which roll to another subject's in their
/// own place as `rollsWords(on:)` does, where `text`, what they read, differs (`WordsStanding`),
/// for words that can stand on several lines, over and under others:
/// both go up by the height of the words going, so ones on two lines and on one never cross, and
/// they are cut off at the lines' top and bottom, as a counter's window does, so neither crosses
/// what is above or below. The bottom goes from the old words' to the new ones' on the roll, with
/// the line under them.
struct RollingLines<Words: View>: View {
    private let subject: String?
    private let text: String
    private let words: () -> Words

    /// By reference and followed in `body`, so the words that roll are new in the very update that
    /// changes them, as a `PrimaryKeyBar`'s key is.
    private final class Box {
        private var standing: WordsStanding
        private var rolled: (to: Int, at: ContinuousClock.Instant)?

        init(_ standing: WordsStanding) {
            self.standing = standing
        }

        func follow(subject: String?, text: String) -> Int {
            let number = standing.follow(subject: subject, text: text)
            if number != rolled?.to ?? 0 {
                rolled = (number, .now)
            }
            return number
        }

        /// A name's lines can break anew a pass after it comes in (`GrowingName`), so every height
        /// measured during a roll belongs to it.
        var isRolling: Bool {
            rolled.map { .now - $0.at < .seconds(Motion.roll) } ?? false
        }
    }

    @State private var box: Box
    /// The words' height as they stand, which the next ones in come up by.
    @State private var height: CGFloat = 0
    /// Where the words are cut off, 0 until measured.
    @State private var bottom: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(subject: String?, text: String, @ViewBuilder words: @escaping () -> Words) {
        self.subject = subject
        self.text = text
        self.words = words
        _box = State(initialValue: Box(WordsStanding(subject: subject, text: text)))
    }

    var body: some View {
        let number = box.follow(subject: subject, text: text)
        ZStack(alignment: .topLeading) {
            words()
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { height in
                    self.height = height
                    withAnimation(box.isRolling && !reduceMotion ? .roll : nil) {
                        bottom = height
                    }
                }
                .id(number)
                .transition(transition)
        }
        .clipShape(LinesClip(bottom: bottom))
        // As the row moves the line, a name over it going from two lines to one, the words going
        // move with it: placed on their own, they stayed where the line had been.
        .geometryGroup()
    }

    private var transition: AnyTransition {
        reduceMotion
            ? .opacity.animation(.fade)
            : .asymmetric(insertion: .offset(y: height), removal: .offset(y: -height))
            .combined(with: .opacity)
            .animation(.roll)
    }

    /// Open at the sides: the box takes the new words' width as they come in, and wider ones
    /// going were cut off at their end.
    private struct LinesClip: Shape {
        var bottom: CGFloat

        nonisolated var animatableData: CGFloat {
            get { bottom }
            set { bottom = newValue }
        }

        nonisolated func path(in rect: CGRect) -> Path {
            let height = bottom > 0 ? bottom : rect.height
            return Path(CGRect(x: -10000, y: 0, width: rect.width + 20000, height: height))
        }
    }
}

#Preview {
    struct Rolling: View {
        @State private var step = 0
        private let days = ["Thursday", "Today", "Tomorrow", "Next Tuesday", "Tuesday, Dec 15"]

        var body: some View {
            VStack(alignment: .leading) {
                ZStack(alignment: .leading) {
                    Text(days[step % days.count])
                        .foregroundStyle(.pp(step % days.count == 1 ? .accent : .textSecondary))
                        .rollsWords(on: step, reduceMotion: false)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .clipped()
                Text("Set \(step % 3 + 1) of 3")
                    .monospacedDigit()
                    .foregroundStyle(.pp(.textSecondary))
                    .rollsCharacters(on: step, number: Double(step % 3), reduceMotion: false)
            }
            .font(.ppRowDetail)
            .padding()
            .contentShape(.rect)
            .onTapGesture { withAnimation(.quickChange) { step += 1 } }
        }
    }
    return Rolling()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.pp(.background))
}
